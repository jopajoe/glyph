// Погода в окне бара: сцена точками (weathersky.frag) с крупной температурой, сутки холмом, неделя.
// Наводишь на график — температура и дождь в этот час; на день недели — всё окно показывает этот день,
// щелчок закрепляет его (ещё раз — обратно к «сейчас»).
import QtQuick
import "../common"

Item {
    id: w
    property var root: null
    property var menu: null
    property bool live: false
    readonly property int fs: root ? root.menuFontSize : 14
    readonly property int fsS: Math.max(10, fs - 2)
    readonly property real u: fs / 14
    function k(v) { return Math.round(v * u); }
    readonly property int m: k(20)
    readonly property int heroH: 2 * k(94)
    readonly property color fg: root ? root.fgColor : "white"
    implicitWidth: 2 * k(170)
    implicitHeight: d ? foot.y + k(38) : heroH
    readonly property var d: root ? root.wData : null

    // ---- что показано сверху: сейчас или день недели под курсором ----
    property int over: -1                // день под курсором
    property int pin: -1                 // закреплённый щелчком
    readonly property int day: over >= 0 ? over : pin
    Timer { id: overOff; interval: 90; onTriggered: w.over = -1 }   // между соседними днями не мигаем сегодняшним
    readonly property var now: {
        if (!root) return null;
        const test = root.wFxCode >= 0;       // проверка: qs ipc call bar weatherFx <код> <день>
        if (!d) return { t: "", code: 3, day: true, wind: 0, text: root.wError ? (root.wStage === "location" ? "can't detect location" : "no forecast, click to retry") : "loading..." };
        if (day >= 0 && day < d.daily.time.length) {
            const c = d.daily.weather_code[day], a = Math.round(d.daily.temperature_2m_min[day]), b = Math.round(d.daily.temperature_2m_max[day]);
            return { t: b + "°", code: c, day: true, wind: windOf(day), form: form(d.daily.time[day], c),
                     text: root.en.toString(new Date(d.daily.time[day] + "T12:00:00"), "dddd") + ", " + root.wDesc(c).toLowerCase() + ", " + a + " to " + b + "°" };
        }
        const c = d.current;
        return { t: Math.round(c.temperature_2m) + "°", code: test ? root.wFxCode : c.weather_code, day: test ? root.wFxDay : !!c.is_day, wind: c.wind_speed_10m, form: form(c.time.slice(0, 13), test ? root.wFxCode : c.weather_code),
                 text: root.wDesc(test ? root.wFxCode : c.weather_code).toLowerCase() + ", feels " + Math.round(c.apparent_temperature) + "°" };
    }
    // форма туч: своя у каждого дня, а у «сейчас» — у каждого часа
    function form(s, c) { let h = c * 7; for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 997; return h; }
    function windOf(i) { const a = d.daily.wind_speed_10m_max; return a && a[i] !== undefined ? a[i] : d.current.wind_speed_10m; }
    property var sc: now
    property real gain: 1
    onNowChanged: {
        if (!sc || !now || !live || (sc.code === now.code && sc.day === now.day && sc.t === now.t && sc.form === now.form)) { sc = now; return; }
        flip.restart();
    }
    SequentialAnimation {
        id: flip
        NumberAnimation { target: w; property: "gain"; to: 0; duration: Fx.ms(110) }
        ScriptAction { script: w.sc = w.now }
        NumberAnimation { target: w; property: "gain"; to: 1; duration: Fx.ms(220) }
    }
    readonly property string kind: {
        const c = sc ? sc.code : 3;
        return c <= 1 ? "clear" : c === 2 ? "partly" : c === 3 ? "cloudy" : c === 45 || c === 48 ? "fog"
             : c >= 51 && c <= 57 ? "drizzle" : c >= 61 && c <= 67 || c >= 80 && c <= 82 ? "rain"
             : c >= 71 && c <= 77 || c === 85 || c === 86 ? "snow" : c >= 95 ? "storm" : "cloudy";
    }
    readonly property bool heavy: !!sc && [63, 65, 67, 75, 81, 82, 86, 96, 99].includes(sc.code)

    ShaderEffect {
        id: sky
        width: w.width; height: w.heroH
        blending: true
        property real time: 40
        readonly property size size: Qt.size(width, height)
        readonly property color ink: w.fg
        readonly property real day: w.sc && w.sc.day ? 1 : 0
        // настоящая фаза: от новолуния 6 января 2000, 18:14 UTC
        readonly property real phase: { const x = (Date.now() / 864e5 - 10962.76) / 29.530588; return x - Math.floor(x); }
        readonly property vector3d orb: w.kind === "clear" ? (day ? Qt.vector3d(124, 38, 21) : Qt.vector3d(124, 42, 32))
            : w.kind === "partly" ? Qt.vector3d(146, 21, 15) : w.kind === "fog" ? Qt.vector3d(126, 34, 18)
            : (w.kind === "rain" || w.kind === "drizzle") && !w.heavy ? Qt.vector3d(158, 14, 11) : Qt.vector3d(0, 0, 0)
        readonly property real cloud: ({ clear: 0, fog: 0, partly: 0.72, drizzle: 0.92, storm: 1.05 })[w.kind] ?? 1
        readonly property vector2d cloudAt: w.kind === "partly" ? Qt.vector2d(-1, 6) : w.kind === "cloudy" ? Qt.vector2d(6, 8) : Qt.vector2d(sc2 ? 7 : 4, 0)
        readonly property bool sc2: cloud2 > 0
        readonly property real cloud2: w.kind === "cloudy" || w.kind === "storm" || w.heavy ? 0.8 : w.kind === "partly" && cseed % 2 < 1 ? 0.5 : 0
        readonly property real cseed: w.sc && w.sc.form !== undefined ? w.sc.form : 7
        readonly property real rain: w.kind === "storm" ? 0.55 : w.kind === "rain" ? (w.heavy ? 0.7 : 0.42) : w.kind === "drizzle" ? 0.2 : 0
        readonly property real snow: w.kind === "snow" ? (w.heavy ? 0.75 : 0.42) : 0
        readonly property real fog: w.kind === "fog" ? 1 : 0
        readonly property real slant: Math.max(0.2, Math.min(1.1, 0.22 + (w.sc ? w.sc.wind : 0) / 45))
        property real flash: 0
        property real seed: 1
        readonly property real gain: w.gain
        readonly property real neg: Theme.light ? 1 : 0
        function hole(t, on) { return on && t.text ? Qt.vector4d(0, t.hTop, t.x + Math.max(t.implicitWidth, t === big ? w.k(88) : 0) + 6, t.hBot - t.hTop) : Qt.vector4d(0, 0, 0, 0); }
        readonly property vector4d hole0: hole(big, true)
        readonly property vector4d hole1: hole(city, true)
        readonly property vector4d hole2: hole(desc, true)
        fragmentShader: Qt.resolvedUrl("weathersky.frag.qsb")
        // 20 кадров в секунду: точкам больше не нужно, и видеокарта почти не занята
        Timer { interval: 50; repeat: true; running: w.live && Settings.fx("weatherMenu") !== false; onTriggered: sky.time += 0.05 }
        Timer {
            interval: 2600; repeat: true; running: w.live && w.kind === "storm" && Settings.fx("weatherMenu") !== false
            onTriggered: { interval = 1800 + Math.random() * 5200; sky.seed = Math.random() * 60; bolt.restart(); }
        }
        SequentialAnimation {
            id: bolt
            PropertyAction { target: sky; property: "flash"; value: 1 }
            PauseAnimation { duration: 70 }
            PropertyAction { target: sky; property: "flash"; value: 0.2 }
            PauseAnimation { duration: 60 }
            PropertyAction { target: sky; property: "flash"; value: 0.9 }
            NumberAnimation { target: sky; property: "flash"; to: 0; duration: 260 }
        }
    }
    MouseArea { width: w.width; height: w.heroH; cursorShape: w.d ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: if (!w.d) w.root.fetchWeather() }

    RollText {
        id: big
        readonly property real hTop: 0        // от самого верха: над цифрой — имя окна на рамке
        readonly property real hBot: cap + capH + 8
        x: w.m - 2; cap: w.k(20)
        text: w.sc ? w.sc.t : ""
        // пиксельный Times чёткий на кратных 32: «5°» — 192, «11°» — 160, «-12°» — 128, чтобы не наезжать на тучу
        font.family: Settings.serif
        font.pixelSize: 32 * Math.max(2, Math.round((text.length > 3 ? 4 : text.length > 2 ? 5 : 6) * w.u))
        color: w.fg
    }
    PicText {
        id: city
        readonly property real hTop: cap - 6
        readonly property real hBot: cap + capH + 8
        x: w.m; cap: w.k(108)
        width: Math.min(implicitWidth, w.width - 2 * w.m); elide: Text.ElideRight
        text: w.root && w.root.wLoc && w.root.wLoc.city ? w.root.wLoc.city : "Weather"
        font.family: Settings.serif; font.pixelSize: 32 * Math.max(1, Math.round(w.u))
        color: w.fg
    }
    PicText {
        id: desc
        readonly property real hTop: cap - 5
        readonly property real hBot: cap + capH + 6
        x: w.m; cap: w.k(130)
        text: w.sc ? w.sc.text : ""
        font.family: w.root ? w.root.fontName : ""; font.pixelSize: w.fs
        color: w.fg
    }

    // ---- сутки ----
    readonly property var hours: {
        if (!d) return [];
        const h = d.hourly, cur = d.current.time.slice(0, 13);
        // сейчас — ближайшие 24 часа, выбранный день — его сутки с полуночи
        let i0 = h.time.findIndex(t => day >= 0 ? t.slice(0, 10) === d.daily.time[day] : t.slice(0, 13) === cur);
        if (i0 < 0) i0 = 0;
        const out = [];
        for (let i = i0; i < h.time.length && out.length < 24; i++) out.push({ now: h.time[i].slice(0, 13) === cur, h: h.time[i].slice(11, 13), t: h.temperature_2m[i], r: h.precipitation_probability[i] ?? 0, c: h.weather_code[i] });
        for (const q of out) if (q.now) q.t = d.current.temperature_2m;
        return out;
    }
    property int hot: -1
    readonly property int nowI: hours.findIndex(q => q.now)      // час «сейчас» на графике; -1 — другой день
    readonly property real x0: m
    readonly property real x1: width - m
    function hx(i) { return x0 + (x1 - x0) * i / Math.max(1, hours.length - 1); }
    Item {
        id: day24
        visible: w.hours.length > 1
        y: w.heroH; width: w.width; height: w.k(18) + 2 * w.k(32)
        // высота кривой в клетках 2 px для каждой колонки
        readonly property int rows: w.k(32)
        readonly property var goal: {
            const hs = w.hours, n = Math.floor(width / 2), out = [];
            if (hs.length < 2) return out;
            let lo = 1e9, hi = -1e9;
            for (const q of hs) { lo = Math.min(lo, q.t); hi = Math.max(hi, q.t); }
            const mid = (lo + hi) / 2, r = Math.max(4, hi - lo) / 2;     // ровный день не раздуваем до гор
            for (let i = 0; i < n; i++) {
                const f = Math.max(0, Math.min(hs.length - 1, (i * 2 - w.x0) / (w.x1 - w.x0) * (hs.length - 1)));
                let s = 0, sw = 0;
                for (let j = Math.max(0, Math.floor(f) - 3); j <= Math.min(hs.length - 1, Math.floor(f) + 4); j++) { const g = Math.exp(-(j - f) * (j - f) / 1.3); s += hs[j].t * g; sw += g; }
                out.push(Math.round((1 - (0.5 + 0.40 * (s / sw - mid) / r)) * (rows - 1)));
            }
            return out;
        }
        property var from: []
        property real mix: 1
        readonly property var ys: mix >= 1 || from.length !== goal.length ? goal : goal.map((v, i) => Math.round(from[i] + (v - from[i]) * mix))
        NumberAnimation { id: morph; target: day24; property: "mix"; from: 0; to: 1; duration: Fx.ms(260); easing.type: Easing.InOutCubic }
        property var last: []
        onGoalChanged: { if (w.live && last.length === goal.length && goal.length) { from = last; mix = 0; morph.restart(); } }
        onYsChanged: last = ys
        function yAt(x) { const a = ys; return a.length ? w.k(18) + 2 * a[Math.max(0, Math.min(a.length - 1, Math.floor(x / 2)))] : 0; }
        // верх кривой под отрезком: подпись шире точки и на склоне налезала бы на холм
        function topOver(x, wd) {
            const a = ys; let m = a.length ? 1e9 : 0;
            for (let i = Math.max(0, Math.floor((x - 4) / 2)); i < a.length && i * 2 <= x + wd + 4; i++) m = Math.min(m, a[i]);
            return w.k(18) + 2 * (m < 1e9 ? m : 0);
        }
        Canvas {
            id: cv
            y: w.k(18); width: parent.width; height: 2 * day24.rows
            readonly property var ys: day24.ys
            readonly property color fg: w.fg
            onYsChanged: requestPaint()
            onFgChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"); c.reset(); c.fillStyle = fg;
                const a = ys, R = day24.rows, b2 = (x, y) => 2 * Math.abs(x - y) + y;
                for (let i = 0; i < a.length; i++) {
                    const t = a[i], pr = i ? a[i - 1] : t;
                    c.fillRect(i * 2, Math.min(t, pr) * 2, 2, 2 * Math.max(1, Math.abs(t - pr)));
                    for (let y = t + 1; y < R; y++) {
                        const th = (16 * b2(i & 1, y & 1) + 4 * b2((i >> 1) & 1, (y >> 1) & 1) + b2((i >> 2) & 1, (y >> 2) & 1) + 0.5) / 64;
                        if (0.72 * Math.pow(1 - y / R, 0.7) + 0.10 > th) c.fillRect(i * 2, y * 2, 2, 2);
                    }
                }
            }
        }
        readonly property int iMax: w.hours.reduce((b, q, i, a) => q.t > a[b].t ? i : b, 0)
        readonly property int iMin: w.hours.reduce((b, q, i, a) => q.t < a[b].t ? i : b, 0)
        component Mark: PicText {
            property int i: 0
            readonly property real px: w.hx(i)
            x: Math.round(Math.max(w.m, Math.min(w.width - w.m - implicitWidth, px - implicitWidth / 2)))
            y: Math.round(day24.topOver(x, implicitWidth) - implicitHeight - 3)
            text: w.hours[i] ? Math.round(w.hours[i].t) + "°" : ""
            font.family: w.root ? w.root.fontName : ""; font.pixelSize: w.fs; color: w.fg
            opacity: w.hot < 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
        }
        Mark { i: day24.iMax }
        Mark { i: day24.iMin; visible: Math.abs(day24.iMin - day24.iMax) > 2 }
        // точка: сейчас или час под курсором
        property real dotX: w.hx(w.hot >= 0 ? w.hot : Math.max(0, w.nowI))
        Behavior on dotX { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
        Rectangle { visible: w.hot >= 0 || w.nowI >= 0; x: Math.round(day24.dotX) - 4; y: day24.yAt(day24.dotX) - 3; width: 8; height: 8; color: w.fg }
        PicText {
            id: hotText
            opacity: w.hot >= 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
            property var q: null
            Connections { target: w; function onHotChanged() { if (w.hot >= 0) hotText.q = w.hours[w.hot]; } }
            x: Math.round(Math.max(w.m, Math.min(w.width - w.m - implicitWidth, day24.dotX - implicitWidth / 2)))
            y: Math.round(Math.min(day24.topOver(x, implicitWidth), day24.yAt(day24.dotX) - 3) - implicitHeight - 2)
            text: q ? q.h + ":00  " + Math.round(q.t) + "°  rain " + q.r + "%" : ""
            font.family: w.root ? w.root.fontName : ""; font.pixelSize: w.fs; color: w.fg
        }
        MouseArea {
            anchors.fill: parent; hoverEnabled: true
            onPositionChanged: e => w.hot = Math.max(0, Math.min(w.hours.length - 1, Math.round((e.x - w.x0) / (w.x1 - w.x0) * (w.hours.length - 1))))
            onExited: w.hot = -1
        }
    }
    Repeater {
        model: w.hours.length > 1 ? 6 : 0
        PicText {
            required property int index
            readonly property var q: w.hours[index * 4]
            x: index === 0 ? w.m : Math.round(w.hx(index * 4) - implicitWidth / 2)
            y: day24.y + day24.height + w.k(3)
            text: !q ? "" : q.now && w.day < 0 ? "now" : q.h
            font.family: w.root ? w.root.fontName : ""; font.pixelSize: w.fsS; color: w.fg; opacity: 0.6
        }
    }

    // ---- неделя ----
    readonly property real cw: (width - 2 * m) / 7
    Repeater {
        model: w.d ? w.d.daily.time.length : 0
        Item {
            id: dayIt
            required property int index
            readonly property bool on: w.day === index
            x: Math.round(w.m + index * w.cw); y: day24.y + day24.height + w.k(20)
            width: Math.round(w.cw); height: w.k(72)
            Rectangle { anchors.fill: parent; color: w.fg; opacity: dayIt.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 90 } } }
            readonly property color col: on ? "#000000" : w.fg
            PicText {
                anchors.horizontalCenter: parent.horizontalCenter; y: w.k(4)
                text: w.root.en.toString(new Date(w.d.daily.time[dayIt.index] + "T12:00:00"), "ddd").slice(0, 2)
                font.family: w.root.fontName; font.pixelSize: w.fsS; color: dayIt.col; opacity: dayIt.on ? 1 : 0.6
            }
            PicText {
                anchors.horizontalCenter: parent.horizontalCenter; y: w.k(32) - implicitHeight / 2
                text: w.root.wGlyph(w.d.daily.weather_code[dayIt.index], true)
                font.family: w.root.iconFont; font.pixelSize: w.k(19); color: dayIt.col
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: w.k(49)
                spacing: w.k(5)
                PicText { text: Math.round(w.d.daily.temperature_2m_max[dayIt.index]); font.family: w.root.fontName; font.pixelSize: w.fs; color: dayIt.col }
                PicText { text: Math.round(w.d.daily.temperature_2m_min[dayIt.index]); font.family: w.root.fontName; font.pixelSize: w.fs; color: dayIt.col; opacity: dayIt.on ? 0.7 : 0.5 }
            }
            MouseArea {
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: { if (containsMouse) { overOff.stop(); w.over = dayIt.index; } else if (w.over === dayIt.index) overOff.restart(); }
                onClicked: w.pin = w.pin === dayIt.index ? -1 : dayIt.index
            }
        }
    }
    onLiveChanged: if (!live) { over = -1; pin = -1; hot = -1; }

    // ---- низ ----
    Item {
        id: foot
        visible: !!w.d
        x: w.m; width: w.width - 2 * w.m
        y: day24.y + day24.height + w.k(20) + w.k(72) + w.k(8)
        Rectangle { width: parent.width; height: 2; color: w.fg; opacity: 0.28 }
        component Pair: Row {
            property string a; property string b
            y: w.k(12); spacing: w.k(6)
            PicText { text: parent.a; font.family: w.root ? w.root.fontName : ""; font.pixelSize: w.fs; color: w.fg; opacity: 0.55 }
            PicText { text: parent.b; font.family: w.root ? w.root.fontName : ""; font.pixelSize: w.fs; color: w.fg }
        }
        readonly property var day0: w.d ? w.d.daily : null
        readonly property int i: Math.max(0, w.day)
        Pair { a: "wind"; b: w.d ? Math.round(w.day >= 0 ? w.windOf(w.day) : w.d.current.wind_speed_10m) + " km/h" : "" }
        Pair { x: Math.round((parent.width - width) / 2) - (sun.sunny ? w.k(10) : 0); a: "rain"; b: foot.day0 ? Math.round(foot.day0.precipitation_probability_max[foot.i] ?? 0) + "%" : "" }
        Pair {
            id: sun
            readonly property bool sunny: !!foot.day0 && !!foot.day0.sunrise
            anchors.right: parent.right
            a: sunny ? "sun" : "humidity"
            b: sunny ? foot.day0.sunrise[foot.i].slice(11, 16) + "-" + foot.day0.sunset[foot.i].slice(11, 16) : w.d ? w.d.current.relative_humidity_2m + "%" : ""
        }
    }
}
