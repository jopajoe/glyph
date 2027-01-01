// Меню программы из трея в окне бара: только строки; ширина — по самой длинной, но в разумных пределах
import QtQuick

PicBase {
    id: pw
    FontMetrics { id: fm; font.family: pw.mono; font.pixelSize: pw.fs }
    readonly property int longest: list.rows.reduce((a, r) => Math.max(a, (r.mark ? 4 : 0) + String(r.label || "").length + (r.sub ? 3 : 0)), 0)
    implicitWidth: 2 * Math.max(k(100), Math.min(k(230), Math.ceil((longest * fm.averageCharacterWidth + 2 * m + k(8)) / 2)))
    implicitHeight: list.height + k(20)
    PicList { id: list; w: pw; y: pw.k(13) }
}
