import QtQuick
import "../common"

// Текст карточки лаунчера, который можно выделить мышью (статья, словарь).
// Выделенное уходит в owner.cardSel — его копирует Ctrl+C.
// Новое содержимое (src) снимает выделение.
TextEdit {
    property var owner: null
    readOnly: true
    selectByMouse: true
    // фокус по клику — иначе Qt снимает выделение мышью, как только кнопку отпустили;
    // клавиши при этом уходят строке поиска (owner.keysItem), так что печатать можно как раньше
    activeFocusOnPress: true
    Keys.forwardTo: owner && owner.keysItem ? [owner.keysItem] : []
    Keys.priority: Keys.BeforeItem
    persistentSelection: true
    wrapMode: TextEdit.WordWrap
    color: Theme.ink("#e6e6e6")
    selectionColor: "#66ffffff"
    selectedTextColor: "#000000"
    renderType: Text.NativeRendering
    font.hintingPreference: Font.PreferFullHinting
    // содержимое задаётся через src: text переписывается, только если строка правда другая —
    // карточка пересобирается (догрузились картинки и т.п.), и каждая перезапись сбрасывала бы выделение
    property string src: ""
    property string _last: ""
    Component.onCompleted: { _last = src; text = src; }
    onSrcChanged: if (src !== _last) { _last = src; text = src; }
    onVisibleChanged: if (!visible) { deselect(); if (activeFocus && owner && owner.keysItem) owner.keysItem.forceActiveFocus(); }
}
