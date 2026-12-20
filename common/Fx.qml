pragma Singleton
import QtQuick

// Общий пресет анимаций для всех qs-конфигов (подключается симлинком common/ в каждой папке).
QtObject {
    // ================= ПЕРЕКЛЮЧАТЕЛЬ ЭФФЕКТА =================
    // "density" — символы проступают через " .:-=+*#%" волной, без мерцания
    // "blocks"  — то же, но блоками " ░▒▓█"
    // "mix"     — плотность + случайные символы на плотных ступенях
    // "glitch"  — старый вариант: готовый текст слева, справа случайный шум
    // "decode"  — вся строка мельтешит широким ASCII-шумом, волна слева направо его "расшифровывает"
    readonly property string style: "density"     // по умолчанию для всех окон

    // свой стиль для отдельного окна: раскомментируй/впиши нужное, пусто — берётся style
    readonly property var styles: ({
        bar:          "",    // подписи в самом баре (воркспейсы, громкость, трей...)
        barTitle:     "decode", // заголовок активного окна в баре: плотный ASCII-шум расшифровывается волной
        barMenu:      "",    // всплывающие меню бара
        volume:       "",
        notifications:"",    // карточки и центр уведомлений
        layoutpopup:  "",
        overview:     "",
        windows:      "",
        screenshot:   "",
        sharepicker:  "",
        lock:         "",
        launcher:     "",
    })
    function styleFor(win) { return (win && styles[win]) || style; }

    readonly property real frameOpacity: Math.max(0, Math.min(1, Number(Settings.fx("frameOpacity") ?? 1)))
    readonly property bool glitchOn: Settings.fx("glitch") !== false
    readonly property string glitchChars: "#%&@$*+=/\\<>01"
    readonly property real spread: 0.6           // насколько "рваный" край волны (0 — ровный)

    // win — имя окна из styles (можно не передавать — будет style по умолчанию)
    function scramble(str, p, win) {
        if (!glitchOn) return p > 0 ? String(str) : "";   // глитч выключен в настройках: текст сразу целиком
        switch (styleFor(win)) {
        case "blocks": return ramped(str, p, " ░▒▓█", 0);
        case "mix":    return ramped(str, p, " .:-=+*#%", 0.35);
        case "glitch": return glitch(str, p);
        case "decode": return decode(str, p);
        default:       return ramped(str, p, " .:-=+*#%", 0);
        }
    }
    function density(str, p) { return ramped(str, p, " .:-=+*#%", 0); }

    // каждый символ проходит шкалу ramp и встаёт в свой; волна слева направо
    // со стабильным разбросом на символ. noise — доля случайных символов на верхней половине шкалы
    function ramped(str, p, ramp, noise) {
        str = String(str);
        if (p >= 1) return str;
        const len = Math.max(1, str.length);
        let o = "";
        for (let j = 0; j < str.length; j++) {
            const c = str[j];
            if (c === " " || c === "\n") { o += c; continue; }
            const h = ((j * 2654435761) % 997) / 997;
            const t = p * (1 + spread) - spread * (0.75 * j / len + 0.25 * h);
            if (t >= 1) o += c;
            else if (t <= 0) o += " ";
            else if (noise > 0 && t > 0.5 && Math.random() < noise)
                o += glitchChars[Math.floor(Math.random() * glitchChars.length)];
            else o += ramp[Math.min(ramp.length - 1, Math.floor(t * ramp.length))];
        }
        return o;
    }

    readonly property string decodeChars: "!#$%&*+-/0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[]^_{|}~"
    function decode(str, p) {
        str = String(str);
        if (p >= 1) return str;
        const len = Math.max(1, str.length);
        let o = "";
        for (let j = 0; j < str.length; j++) {
            const c = str[j];
            if (c === " ") { o += c; continue; }
            const h = ((j * 2654435761) % 997) / 997;
            const t = p * (1 + spread) - spread * (0.8 * j / len + 0.2 * h);
            // у края волны настоящая буква проблёскивает сквозь шум всё чаще
            if (t >= 1 || (t > 0.5 && Math.random() < (t - 0.5) * 2)) o += c;
            else if (t <= -0.35) o += " ";
            else o += decodeChars[Math.floor(Math.random() * decodeChars.length)];
        }
        return o;
    }

    function glitch(str, p) {
        str = String(str);
        if (p >= 1) return str;
        const n = Math.floor(Math.max(0, p) * str.length);
        let o = str.slice(0, n);
        for (let j = n; j < str.length; j++)
            o += str[j] === " " ? " " : glitchChars[Math.floor(Math.random() * glitchChars.length)];
        return o;
    }

    // скорость анимаций из настроек Glyph (2 — вдвое быстрее, 0.5 — вдвое медленнее)
    readonly property real speed: Math.max(0.25, Math.min(4, Number(Settings.fx("animSpeed")) || 1))
    function ms(base) { return Math.max(1, Math.round(base / speed)); }

    // ---- тайминги окна ----
    readonly property int revealMs: ms(450)          // всё проявление строк, независимо от высоты окна
    function revealStep(total) { return total * 16 / revealMs; }   // шаг для Timer с interval 16
    readonly property int closeMs: ms(260)           // закрытие: линия сматывается и строки уходят в шум одновременно
    readonly property int closeEasing: Easing.InQuad

    // ---- смена размера окна (рамка растёт/сжимается под содержимое) ----
    // одна настройка для всех: центр уведомлений, сворачивание карточек, словарь в баре
    readonly property int resizeMs: ms(300)
    readonly property int resizeEasing: Easing.InOutCubic
    // сжатие поверхности окна — одним шагом после анимации (см. HeldSize.qml), пауза тишины перед ним
    readonly property int resizeSettleMs: 60

    // ---- плавная прокрутка списков (окно текста песни, лаунчер) ----
    readonly property int scrollMs: ms(450)
    readonly property int scrollEasing: Easing.OutCubic

    // ---- "clear all" (центр уведомлений): строки уходят в шум волной, затем пустой список проявляется ----
    readonly property int clearOutMs: ms(420)
    readonly property int clearInMs: ms(320)

    // ---- разделители внутри окон (режим линии) ----
    readonly property real sepInset: 1.5          // отступ от рамки, в ширинах символа
    readonly property real sepPad: 0.5            // доп. высота строки-разделителя, в долях строки (воздух вокруг)

    // ---- ASCII-рамка -> белая линия ----
    readonly property int morphMs: ms(420)
    readonly property int morphEasing: Easing.OutQuad
    // линия стартует за столько "строк" до конца проявления — без паузы между фазами
    readonly property real morphLead: 1
    // ASCII гаснет с задержкой, пока линия уже бежит
    function asciiFade(m) { return Math.max(0, Math.min(1, (m - 0.3) / 0.7)); }
}
