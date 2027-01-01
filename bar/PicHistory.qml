import QtQuick

// История за последние минуты во всю ширину окна: масштаб — по пику (кратно 25%), под мышью значение в тот момент
Item {
    id: r
    property var w: null
    property var hist: []                // 0..1
    property int span: 60
    property real step: 2                // секунд между замерами
    width: w ? w.width : 0; height: w ? w.k(70) : 70
    readonly property real peak: Math.max(0.25, Math.ceil(Math.max(0, ...(hist.length ? hist : [0])) * 4) / 4)
    readonly property int at: ma.containsMouse ? Math.round((1 - ma.mouseX / width) * (span - 1)) : -1      // замеров назад
    PicText {
        x: r.w ? r.w.m : 0; y: r.w ? r.w.k(7) : 0
        text: { const v = r.at >= 0 ? r.hist[r.hist.length - 1 - r.at] : undefined; return r.at < 0 ? "last " + Math.round(r.span * r.step / 60) + " min" : v === undefined ? "no data yet" : (r.at * r.step) + " s ago  " + Math.round(v * 100) + "%"; }
        font.family: r.w ? r.w.mono : ""; font.pixelSize: r.w ? r.w.fsS : 12; color: r.w ? r.w.fg : "white"; opacity: 0.6
    }
    PicText {
        x: r.width - (r.w ? r.w.m : 0) - implicitWidth; y: r.w ? r.w.k(7) : 0
        text: "scale " + Math.round(r.peak * 100) + "%"
        font.family: r.w ? r.w.mono : ""; font.pixelSize: r.w ? r.w.fsS : 12; color: r.w ? r.w.fg : "white"; opacity: 0.6
    }
    PicGraph { id: g; y: r.height - height; width: r.width; height: r.w ? 2 * r.w.k(21) : 42; hist: r.hist; span: r.span; max: r.peak; fg: r.w ? r.w.fg : "white" }
    Rectangle { visible: ma.containsMouse; x: Math.round(ma.mouseX / 2) * 2; y: g.y; width: 2; height: g.height; color: r.w ? r.w.fg : "white" }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true }
}
