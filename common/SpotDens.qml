import QtQuick

// Авто-плотность окна оболочки — у каждого своя: замер идёт ровно под ним, сразу при показе (пока оно не нарисовано),
// а дальше, когда окно раскрылось, — под ним с вычетом его же фона (common/backdrop.py). Общей «по середине экрана»
// нет: в углу она врала, а посередине запаздывала.
// Окну: SpotDens { id: spot; key: "..."; screen: ...; rect: [x, y, w, h]; on: ... }   rect — где окно будет, без анимаций
//       фон — Theme.bg(0.6, spot), в ThemeFx — spot: spot
QtObject {
    id: s
    property string key
    property string kind: "win"        // чей фон: "win" — окон, "bar" — бара (текст песни)
    property var screen: null
    property var rect: null            // в координатах экрана
    property bool on: false            // показано (до начала закрытия)

    property real want: 0              // нужная плотность, в единицах ползунка
    property real auto: want
    property real fromAuto: 0          // она же у старой темы, пока идёт волна смены темы
    property var seen: null            // [hi, lo] под окном по последнему замеру
    property int n: 0                  // номер показа: ответ на прошлый показ не наш
    property bool _jump: false
    property int _ms: 160
    Behavior on auto { enabled: !s._jump; NumberAnimation { duration: s._ms; easing.type: Easing.OutQuad } }

    readonly property var geo: on && screen && rect && rect[2] > 8 && rect[3] > 8
        ? [screen.x + rect[0], screen.y + rect[1], rect[2], rect[3]].map(v => Math.round(v)) : null
    readonly property string geoKey: geo ? geo.join() : ""
    readonly property real alpha: Theme.spotAlpha(s)
    // окно раскрылось, не двигается и плотность не меняется — его фон на экране целиком, его можно вычитать
    readonly property bool steady: geo !== null && !_settle.running && !_fading.running
    property Timer _settle: Timer { interval: Fx.revealMs + Fx.morphMs + 100 }
    property Timer _fading: Timer { interval: 120 }
    property Timer _closing: Timer { interval: Fx.closeMs + 150 }
    property bool _live: false

    function sync() {
        if (geoKey === "") {
            if (_live) { _live = false; _closing.restart(); Theme.spotOff(s); }
            return;
        }
        _settle.restart();
        if (_live) { Theme.spotMoved(); return; }
        _live = true;
        // показали снова, не дождавшись конца закрытия: под окном ещё наш фон — оставляем прежнюю плотность
        if (!_closing.running) { n++; put(0, 0); }
        Theme.spotOn(s);
    }
    onGeoKeyChanged: sync()
    onSteadyChanged: if (_live) Theme.spotMoved()
    onAlphaChanged: if (_live) _fading.restart()
    function put(d, ms) { _jump = ms <= 0; _ms = ms; want = d; _jump = false; }
    Component.onCompleted: if (geoKey !== "" && !_live) sync()
    Component.onDestruction: if (_live) Theme.spotOff(s)
}
