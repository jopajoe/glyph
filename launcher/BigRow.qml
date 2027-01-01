import QtQuick
import Quickshell
import "../common"
import "answers.js" as Ans

// Строка списка лаунчера в стиле big: номер, значок точками, имя, точки до описания
Item {
    id: q
    property var app: null               // ModLauncher
    property int i: -1                   // какая строка результатов
    property int line: 0                 // на какой высоте окна — для появления
    property bool num: true
    property real screenW: 2560
    property bool slide: false           // стиль card: белая полоса одна на весь список и ездит между строками
    property real barY: height           // где она относительно этой строки
    readonly property var r: app && i >= 0 ? app.results[i] || null : null
    readonly property bool hot: r !== null && i === app.sel && i !== app.onPlate
    // действия по Shift: строка проступает из шума, каждая следующая чуть позже
    readonly property int xk: app && app.xCount > 0 && i > app.shiftAt && i <= app.shiftAt + app.xCount ? i - app.shiftAt : 0
    readonly property real xp: xk ? Math.max(0, Math.min(1, app.xReveal * (1 + 0.25 * app.xCount) - 0.25 * (xk - 1))) : 1
    property real cut: height            // сколько строки видно сверху, пока она раскрывается
    readonly property real p: app ? Math.min(xp, app.rowP(line)) : 1
    visible: r !== null && p > 0
    // строка только что ушла с плашки — белая полоса сматывается
    property real hp: 0
    property int lastI: -1
    onIChanged: { if (app && !app.jump && i >= 0 && i === app.homeWas) { hp = 1; fall.restart(); } lastI = i; }
    NumberAnimation { id: fall; target: q; property: "hp"; to: q.hot ? 1 : 0; duration: Fx.ms(220); easing.type: Easing.OutCubic }
    onHotChanged: { fall.stop(); hotA.to = hot ? 1 : 0; hotA.restart(); }
    NumberAnimation { id: hotA; target: q; property: "hp"; duration: Fx.ms(110); easing.type: Easing.OutCubic }
    readonly property bool isApp: r !== null && (r.kind === "app" || r.kind === "appact" || r.kind === "x" && !!r.e)
    readonly property string name: !r ? "" : r.kind === "app" ? r.e.name : slide && r.kind === "guide" ? r.ex : slide && r.cur ? r.sum + " " + r.cur.toLowerCase() : r.kind === "calc" ? String(r.label).replace(/^= /, "") : String(r.label)
    readonly property string desc: !r ? "" : r.kind === "app" ? r.e.genericName || r.e.comment || "" : slide && r.kind === "guide" ? r.what : slide && r.cur ? q.i === 0 ? "answer" : "" : String(r.desc || "")
    readonly property int x0: num ? 44 : 14
    readonly property string clip0: slide && r !== null && r.kind === "clip" ? Ans.clipSign(r.label, r.sign === "#") : ""

    // строка нарисована один раз светлым, а пока по ней едет белая полоса — ещё раз чёрным, обрезанным по полосе
    Item {
        width: q.width; height: Math.min(q.height, q.cut); clip: q.cut < q.height
        Face { width: q.width; height: q.height }
        Loader {
            active: !q.slide && q.hp > 0
            sourceComponent: Rectangle {
                width: Math.round(q.width * q.hp); height: q.height; clip: true
                color: q.r && q.r.red ? q.app.depsRed : Theme.ink("#e6e6e6")
                Face { width: q.width; height: q.height; hot: true }
            }
        }
        Loader {
            active: q.slide && q.r !== null && Math.abs(q.barY) < q.height
            sourceComponent: Rectangle {
                y: Math.max(0, Math.round(q.barY)); width: q.width; height: q.height - Math.abs(Math.round(q.barY)); clip: true
                opacity: Math.min(1, q.p * 1.5)
                color: q.r && q.r.red ? q.app.depsRed : Theme.ink("#e6e6e6")
                Face { y: -parent.y; width: q.width; height: q.height; hot: true }
            }
        }
    }
    component Face: Item {
        id: f
        property bool hot: false
        readonly property color fg: hot ? "#000000" : q.r && q.r.red ? q.app.depsRed : Theme.ink("#e6e6e6")
        readonly property real dim: hot ? 0.75 : 0.5
        BigText { visible: q.num; width: 32; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: q.app ? q.app.scramble(q.xk ? "" : String(q.i + 1 - (q.app.xCount > 0 && q.i > q.app.shiftAt ? q.app.xCount : 0)), q.p) : ""; color: f.fg; o: f.dim * 0.85 }
        BigPic {
            x: q.x0; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22
            src: q.isApp && q.r.e.icon ? Quickshell.iconPath(q.r.e.icon, true) : ""
            inv: f.hot; opacity: q.p
        }
        Text {
            id: sg
            x: q.x0; width: 22; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignHCenter
            visible: q.r !== null && !q.isApp
            color: q.r && q.r.swatch ? q.r.swatch : f.fg
            font.family: q.clip0 || q.r && q.r.nerd ? "JetBrainsMono Nerd Font" : Settings.mono
            font.pixelSize: q.r && q.r.kind === "sym" ? 17 : 16
            font.hintingPreference: Font.PreferFullHinting; renderType: Text.NativeRendering
            readonly property string sign: !q.r ? "" : q.clip0 || q.r.sign || (q.r.kind === "fx" ? "$" : "=")
            text: !q.r ? "" : q.r.kind === "sym" ? (q.p > 0.5 ? sign : "") : q.app.scramble(sign, q.p)
            // светлая тема: цветное (эмодзи, образец цвета) остаётся в своих цветах
            layer.enabled: Theme.fxActive && q.r !== null && (!!q.r.swatch || q.r.kind === "sym" && !q.r.nerd)
            layer.effect: ThemeKeep { src: sg; winX: 0; screenW: q.screenW }
        }
        // набранные буквы яркие, остальное тусклее
        BigText {
            id: nm
            x: q.x0 + 32
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, (q.width - x) * (q.desc ? 0.68 : 1) - 12)
            elide: Text.ElideRight
            color: f.fg
            readonly property bool mark: q.p >= 1 && q.r !== null && q.r.at >= 0
            textFormat: mark ? Text.StyledText : Text.PlainText
            text: {
                const r = q.r, n = q.name.replace(/\n/g, " ");
                if (!r) return "";
                if (!(q.p >= 1 && r.at >= 0)) return q.app.scramble(n, q.p);
                const e = s => q.app.escH(s), dm = s => s ? "<font color='" + q.app.mixC("" + f.fg, f.hot ? "#ffffff" : "#000000", 0.42) + "'>" + e(s) + "</font>" : "";
                return dm(n.slice(0, r.at)) + e(n.slice(r.at, r.at + r.len)) + dm(n.slice(r.at + r.len));
            }
        }
        BigText {
            id: ds
            anchors.right: parent.right; anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, q.width - nm.x - nm.width - 40))
            elide: Text.ElideRight
            text: q.app ? q.app.scramble(q.desc, q.p) : ""; color: f.fg; o: f.dim
        }
        Item {   // точки между именем и описанием
            visible: q.desc !== "" && width > 12
            x: nm.x + nm.width + 8; width: ds.x - x - 8; height: parent.height; clip: true
            BigText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: ".".repeat(Math.max(0, Math.ceil(parent.width / 7))); color: f.fg; o: 0.25 * q.p }
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: q.app !== null && q.app.open
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: m => {
            // строки меняются под неподвижным курсором — это не движение мыши
            const g = mapToItem(null, m.x, m.y), a = q.app;
            if (!a.hoverPos) { a.hoverPos = { x: g.x, y: g.y }; return; }
            if (Math.abs(g.x - a.hoverPos.x) + Math.abs(g.y - a.hoverPos.y) < 4) return;
            a.hoverPos = { x: g.x, y: g.y };
            a.hoverSel(q.i);
        }
        onClicked: m => { q.app.shiftLaunch = (m.modifiers & Qt.ShiftModifier) !== 0; q.app.launch(q.i); q.app.shiftLaunch = false; }
        onWheel: w => q.app.wheelBy(w.angleDelta.y)
    }
}
