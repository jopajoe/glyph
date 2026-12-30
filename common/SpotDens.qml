import QtQuick

// Своя авто-плотность окна, которое стоит не посреди экрана: уведомления, громкость, раскладка, карточки.
// Theme.autoWin меряется по середине экрана: тёмное окно там, светлые обои в углу — и текст в углу не прочитать.
// Здесь замер идёт ровно под этим окном: сразу при показе (пока оно не нарисовано), а дальше, когда окно
// раскрылось, — под ним с вычетом его же фона (common/backdrop.py).
// Окну: SpotDens { id: spot; key: "..."; screen: ...; rect: [x, y, w, h]; on: ... }
//       фон — Theme.bg(0.6, spot), в ThemeFx — spot: spot
QtObject {
    id: s
    property string key
    property var screen: null
    property var rect: null            // в координатах экрана
    property bool on: false            // показано (до начала закрытия)

    property real want: 0              // нужная плотность, в единицах ползунка
    property real auto: want
    property real fromAuto: 0          // она же у старой темы, пока идёт волна смены темы
    property bool loose: false         // тема сменилась: следующий замер принять, даже если он меньше
    property int n: 0                  // номер показа: ответ на прошлый показ не наш
    property bool _jump: false
    property int _ms: 160
    Behavior on auto { enabled: !s._jump; NumberAnimation { duration: s._ms; easing.type: Easing.OutQuad } }

    readonly property var geo: on && screen && rect && rect[2] > 8 && rect[3] > 8
        ? [screen.x + rect[0], screen.y + rect[1], rect[2], rect[3]].map(v => Math.round(v)) : null
    readonly property string geoKey: geo ? geo.join() : ""
    // окно раскрылось и не двигается — его фон на экране целиком, его можно вычитать
    readonly property bool steady: geo !== null && !_settle.running
    property Timer _settle: Timer { interval: Fx.revealMs + Fx.morphMs + 100 }
    property Timer _closing: Timer { interval: Fx.closeMs + 150 }
    property bool _live: false

    onGeoKeyChanged: {
        if (geoKey === "") {
            if (_live) { _live = false; _closing.restart(); Theme.spotOff(s); }
            return;
        }
        _settle.restart();
        if (_live) { Theme.spotMoved(); return; }
        _live = true;
        // показали снова, не дождавшись конца закрытия: под окном ещё наш фон — оставляем прежнюю плотность
        if (!_closing.running) { n++; _jump = true; want = 0; _jump = false; }
        Theme.spotOn(s);
    }
    onSteadyChanged: if (_live) Theme.spotMoved()
    function put(d, ms) { _ms = ms; want = d; }
    Component.onDestruction: if (_live) Theme.spotOff(s)
}
