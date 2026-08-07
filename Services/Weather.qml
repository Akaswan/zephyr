pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Current conditions and a three-day forecast, for the clock pill and the calendar panel.
//
// wttr.in's `format=j1`, over curl, and that is three decisions worth recording:
//
//   - **One request, everything in it.** Open-Meteo is the obvious alternative and it is
//     better data, but it takes coordinates -- so it is a geolocation call plus a forecast
//     call plus a reverse-geocode for the place name. wttr.in geolocates by IP, names the
//     place, and returns current conditions, three days of forecast and the sun times in a
//     single response. Three wakeups a hour became one.
//   - **No API key.** Everything in this shell has to keep working on a fresh machine with
//     nothing configured, and a key is a setup step that fails silently much later.
//   - **curl, not XMLHttpRequest.** QML's XHR is available, but every other network-facing
//     service here is a Process, and a Process is the thing that can be killed, timed out
//     and have its exit code read.
//
// Half-hourly, and that interval is the whole battery story: this is one small HTTPS
// request, so unlike the update check (which spawns a database sync) it does not need to
// stop on battery. Weather that is thirty minutes stale is still weather; weather that is
// only correct while plugged in is a broken readout.
//
// Temperatures come back in both scales in the same payload, so switching units is a
// re-read rather than a re-fetch. Only the location can invalidate what we hold.
Singleton {
    id: root

    readonly property bool enabled: Settings.weatherEnabled
    readonly property bool imperial: Settings.weatherUnits === "imperial"

    // Empty means "wherever this machine looks like it is", which is wttr.in's own default.
    readonly property string location: String(Settings.weatherLocation ?? "").trim()

    property bool loading: false
    property string error: ""
    property double updatedAt: 0

    // The parsed response, held whole. Every reading below is a view onto it, so a unit
    // change or a new sunset moves all of them together and none of them can go stale
    // relative to the others.
    property var payload: null

    readonly property var conditions: root.payload?.current_condition?.[0] ?? null

    // Gated on `enabled` as well as on having a payload, so turning weather off empties
    // the clock pill and the card in the same frame. The payload itself is kept: turning
    // it back on within the half hour should not mean staring at "Fetching…" first.
    readonly property bool hasData: root.enabled && root.conditions !== null

    // ---- where ----------------------------------------------------------
    readonly property var area: root.payload?.nearest_area?.[0] ?? null

    readonly property string place: {
        if (!root.area)
            return root.location;
        const city = root.area.areaName?.[0]?.value ?? "";
        const region = root.area.region?.[0]?.value ?? "";
        if (city && region && city !== region)
            return city + ", " + region;
        return city || region || root.location;
    }

    // ---- now ------------------------------------------------------------
    readonly property int temperature: root.reading(root.conditions?.temp_C, root.conditions?.temp_F)
    readonly property int feelsLike: root.reading(root.conditions?.FeelsLikeC, root.conditions?.FeelsLikeF)
    readonly property int wind: root.reading(root.conditions?.windspeedKmph, root.conditions?.windspeedMiles)

    readonly property int humidity: Number(root.conditions?.humidity ?? 0)
    readonly property int uvIndex: Number(root.conditions?.uvIndex ?? 0)
    readonly property int code: Number(root.conditions?.weatherCode ?? 113)
    readonly property string description: root.conditions?.weatherDesc?.[0]?.value ?? ""

    readonly property string degrees: "°" + (root.imperial ? "F" : "C")
    readonly property string windUnit: root.imperial ? "mph" : "km/h"

    // The temperature as it goes in a bar pill: no space, no unit letter. The letter is
    // what makes this too wide for the bar, and next to a sun glyph it is not ambiguous.
    readonly property string barText: root.hasData ? root.temperature + "°" : ""

    readonly property string icon: root.iconFor(root.code, root.isDay)

    // ---- the sun ---------------------------------------------------------
    // Which half of the day it is, for the day/night icon pair. Read off today's forecast
    // rather than computed from latitude: the payload already carries both times, and a
    // sunrise this shell derived itself would be one more thing that can disagree with the
    // one it is displaying two lines further down.
    readonly property var astronomy: root.payload?.weather?.[0]?.astronomy?.[0] ?? null
    readonly property string sunrise: root.astronomy?.sunrise ?? ""
    readonly property string sunset: root.astronomy?.sunset ?? ""

    readonly property bool isDay: {
        const rise = root.minutesOf(root.sunrise);
        const set = root.minutesOf(root.sunset);
        if (rise < 0 || set < 0)
            return true;
        const now = clock.date.getHours() * 60 + clock.date.getMinutes();
        return now >= rise && now < set;
    }

    // Minute precision for the same reason the bar clock uses it: crossing sunset is the
    // only thing this drives, and that is not a per-second event.
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ---- the forecast ----------------------------------------------------
    // Normalised here rather than at the call site, so the panel renders rows of a shape
    // this file defines instead of reaching into wttr.in's field names itself. Three days
    // is everything the endpoint returns.
    readonly property var forecast: (root.payload?.weather ?? []).map((day, index) => {
        // Midday, not the daily average: the code and description are hourly, and the
        // 3-hourly slots run 0..21, so slot 4 is 12:00 -- the one a person means when they
        // ask what tomorrow looks like.
        const midday = day.hourly?.[4] ?? day.hourly?.[0] ?? ({});
        return {
            date: day.date,
            label: root.dayLabel(day.date, index),
            high: root.reading(day.maxtempC, day.maxtempF),
            low: root.reading(day.mintempC, day.mintempF),
            code: Number(midday.weatherCode ?? 113),
            description: midday.weatherDesc?.[0]?.value ?? "",
            // Day rows always take the daytime glyph: a forecast row is about a day, not
            // about the moment you happen to be reading it.
            icon: root.iconFor(Number(midday.weatherCode ?? 113), true),
            rain: Number(midday.chanceofrain ?? 0),
            sunrise: day.astronomy?.[0]?.sunrise ?? "",
            sunset: day.astronomy?.[0]?.sunset ?? ""
        };
    })

    // ---- helpers ---------------------------------------------------------
    // Both scales arrive in every payload, so a reading is a choice between two fields
    // rather than a conversion. Rounded because wttr.in already reports whole degrees and
    // a "72.0" in a bar pill is a digit of noise.
    function reading(metric, imperialValue): int {
        const v = root.imperial ? imperialValue : metric;
        return v === undefined || v === null ? 0 : Math.round(Number(v));
    }

    // "06:50 AM" -> minutes past midnight, or -1 if the field is missing or unparseable.
    function minutesOf(time: string): int {
        const m = String(time ?? "").match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i);
        if (!m)
            return -1;
        let h = Number(m[1]) % 12;
        if (m[3] && m[3].toUpperCase() === "PM")
            h += 12;
        else if (!m[3])
            h = Number(m[1]);
        return h * 60 + Number(m[2]);
    }

    // "Today" / "Tomorrow" rather than a date for the two rows where the reader would
    // otherwise have to do the arithmetic to find out whether the row is now.
    function dayLabel(date: string, index: int): string {
        if (index === 0)
            return "Today";
        if (index === 1)
            return "Tomorrow";
        const parts = String(date ?? "").split("-");
        if (parts.length !== 3)
            return date;
        return Qt.formatDate(new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])), "dddd");
    }

    // World Weather Online's condition codes, which is what wttr.in reports, mapped onto
    // Material Symbols. Grouped by what the sky is doing rather than one arm per code:
    // "moderate or heavy sleet showers" and "patchy sleet possible" are one glyph, and
    // forty single-code arms would be forty chances to typo a ligature the font silently
    // renders as text.
    function iconFor(code: int, day: bool): string {
        switch (code) {
        case 113:
            return day ? "clear_day" : "clear_night";
        case 116:
            return day ? "partly_cloudy_day" : "partly_cloudy_night";
        case 119:
        case 122:
            return "cloud";
        case 143:
        case 248:
        case 260:
            return "foggy";
        case 176:
        case 263:
        case 266:
        case 293:
        case 296:
        case 353:
            return "rainy_light";
        case 299:
        case 302:
        case 356:
            return "rainy";
        case 305:
        case 308:
        case 311:
        case 314:
        case 359:
            return "rainy_heavy";
        case 179:
        case 182:
        case 185:
        case 281:
        case 284:
        case 317:
        case 320:
        case 362:
        case 365:
            return "weather_mix";
        case 200:
        case 386:
        case 389:
        case 392:
        case 395:
            return "thunderstorm";
        case 323:
        case 326:
        case 329:
        case 332:
        case 368:
            return "weather_snowy";
        case 227:
        case 230:
        case 335:
        case 338:
        case 371:
            return "snowing_heavy";
        case 350:
        case 374:
        case 377:
            return "weather_hail";
        }
        return day ? "clear_day" : "clear_night";
    }

    // ---- fetching --------------------------------------------------------
    function refresh() {
        if (!root.enabled || fetch.running)
            return;
        root.loading = true;
        // Cleared only on the way in. A failed refresh that left the previous error up
        // would make a recovered connection look like it was still down.
        root.error = "";
        fetch.command = ["curl", "-sfL", "--max-time", "20", "-A", "curl/zephyr", "https://wttr.in/" + encodeURIComponent(root.location) + "?format=j1"];
        fetch.running = true;
    }

    Process {
        id: fetch

        stdout: StdioCollector {
            onStreamFinished: {
                const body = String(text).trim();
                if (!body)
                    return;
                try {
                    const parsed = JSON.parse(body);
                    if (parsed && parsed.current_condition) {
                        root.payload = parsed;
                        root.updatedAt = Date.now();
                        root.error = "";
                    }
                } catch (e) {
                    root.error = "Unreadable response from wttr.in";
                }
            }
        }

        // curl's -f turns an HTTP error into a non-zero exit, so this one branch covers a
        // dead network, a rate-limited endpoint and a location wttr.in does not know. What
        // is already on screen stays there: last-known weather beats an empty card.
        onExited: exitCode => {
            root.loading = false;
            if (exitCode === 0)
                return;
            root.error = exitCode === 127 ? "curl is not installed" : (root.location ? "No weather for “" + root.location + "”" : "Could not reach wttr.in");
        }
    }

    Timer {
        interval: 1800000                     // 30 minutes
        repeat: true
        running: root.enabled
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // Only the location invalidates the payload; units are already both in it. Settings
    // loads asynchronously, so this also covers the first run, where the timer has
    // already fired once against an empty location before the file came back.
    onLocationChanged: root.refresh()
}
