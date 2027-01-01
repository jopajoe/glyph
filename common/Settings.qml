pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Пользовательские настройки шелла: ~/.config/quickshell/settings.json.
// Файл читается на лету (сохранил — бар сразу перестроился). Чего нет в файле — берётся из defaults.
// Окно настроек будет просто переписывать этот файл.
Singleton {
    id: st

    readonly property var defaults: ({
        bar: {
            cpu: true, gpu: true, ram: true, layout: true,
            bluetooth: true, mic: true, volume: true, cava: true,
            tray: true, weather: true, clock: true, bell: true,
            fontSize: 12, menuSize: "16",   // меню бара: размер текста; "same as bar" — как бар
            cavaPos: "group",     // group — в правой группе, center — по центру бара
            separator: "none",    // между группами модулей: none — просто зазор, или знак: | / · •
            wsNum: "arcade",      // номера воркспейсов: arcade / roman / keycap / dice / kanji / times / bold (bar/WsNum.qml)
            distro: "auto",       // логотип системы в баре: auto — из /etc/os-release, или id из bar/distros.js
            titleAnim: "roll"  // смена окна в заголовке бара: roll / typing / flip / decode / none (bar/WinTitle.qml)
        },
        // шрифты всей оболочки: моноширинный (сетка ASCII) и крупный (заголовки, словарь)
        look: { mono: "Terminus (TTF)", serif: "Pixelated Times New Roman" },
        // левая часть бара: что видно (порядок — left.order)
        left: {
            arch: true, dict: true, pomo: true, screen: true, theme: true, ws: true, title: true
        },
        // погода: mode auto — город по IP, manual — city (пример: "Berlin", "Москва")
        weather: { mode: "auto", city: "" },
        clock: { cities: [] },        // закреплённые города в календаре: [{ name, zone }]
        // меню сети: куда пинговать — 1.1.1.1 / 8.8.8.8 / gateway (роутер) / custom (pingCustom: адрес или домен)
        net: { ping: "1.1.1.1", pingCustom: "" },
        // визуализатор: bars — сколько столбиков (ширина в баре), height — доля высоты
        cava: { style: "dots", bars: 72, framerate: 60, autosens: true, sensitivity: 100, noise: 85, monstercat: false, lowCut: 50, highCut: 10000, height: 0.95, paused: "dim" },
        // картинка по центру бара
        barImg: { path: "", zoom: 1, x: 0, y: 0.5, fade: 0.3, opacity: 0.6 },
        launcher: {
            wiki: true,       // Википедия и словарь в карточке
            calc: true,       // калькулятор (qalc)
            symbols: true,    // эмодзи и символы
            toy: "off",       // справа при пустом поиске: off | auto | bonsai | cowsay (по умолчанию нет)
            toyColors: "natural",
            style: "big",     // card — список и карточка выбранного, big — выбранное крупно на плашке, tui — как программа в терминале, classic — прежний вид
            pos: "center",    // center / top / bottom — по центру по горизонтали; custom — по x/y (px)
            x: 0, y: 0
        },
        // бар на пустом воркспейсе: compact — плашка по центру (раздвигается при наведении),
        // hide — уезжает совсем, full — как обычно; anim — как бар появляется / прячется
        empty: {
            mode: "compact", anim: "expand",
            pillWs: true, pillTime: true, pillWeather: true, pillDate: false
        },
        fx: {
            opacityMode: "auto", autoMax: 0.85,
            // светлая тема — своя прозрачность (белое полупрозрачное над обоями серое): плотнее
            opacityModeLight: "auto", autoMaxLight: 1, barOpacityLight: 0.9, winOpacityLight: 0.9,   // autoMax — предел авто-плотности; auto — фон плотнее, когда под ним светло (ползунки — минимум); manual — как на ползунках
            barOpacity: 0.6,   // плотность фона бара (0 — прозрачный, 1 — сплошной)
            // оттенок фона бара: пресет или custom (hue 0..360); яркость (с 0.5 — светлый цвет, светлая тема; там по умолчанию 1: бледнее фон выходил серым), насыщенность
            barTint: "none", barTintHue: 200, barTintL: 0.25, barTintLLight: 1, barTintSat: 0.75,
            barTintLight: "none", barTintHueLight: 200, barTintSatLight: 0.75,   // светлая тема — свой тинт
            winTint: "none", winTintHue: 200, winTintL: 0.25, winTintLLight: 1, winTintSat: 0.75,
            winTintLight: "none", winTintHueLight: 200, winTintSatLight: 0.75,   // то же для окон; "same as bar" — как у бара
            // оттенок текста, значков и рамок (обе темы сразу): none / wallpaper / contrast (непохожий на фон бара) / пресет / custom
            textTint: "none", textTintHue: 40, textTintSat: 0.6,
            wallFile: "",       // для оттенка "wallpaper": свой файл, если обои не нашлись сами
            matugenSkip: "qbittorrent",   // этим программам matugen цвета не меняет: только светлая/тёмная (через Kvantum)
            matugen: "off", matugenScheme: "content", matugenKitty: true, matugenGtk: true, matugenQt: true,     // on — цвет обоев (и видео) отдавать matugen: приложения по его шаблонам
            winOpacity: 0.6,
            corners: false,    // утолщённые уголки у всех окон (common/Corners.qml)
            frameOpacity: 1,   // рамки и уголки больших окон (лаунчер, словарь, настройки...)   // плотность фона окон: меню бара, лаунчер, словарь, настройки, уведомления, OSD
            weatherBar: true, weatherBarGain: 0.7,     // анимация погоды в баре у часов
            weatherMenu: true,  // картинка в окне погоды двигается
            micLine: true,                             // линия уровня микрофона в баре
            glitch: true,                              // шум из символов при открытии/закрытии окон и при наборе
            animSpeed: 1                               // скорость анимаций окон (2 — вдвое быстрее)
        }
    })
    property var data: ({})

    function get(sect, key) {
        const s = data[sect];
        if (s && s[key] !== undefined) return s[key];
        return defaults[sect] ? defaults[sect][key] : undefined;
    }
    readonly property string mono: get("look", "mono") || "Terminus (TTF)"
    readonly property string serif: get("look", "serif") || "Pixelated Times New Roman"
    // предел шрифта бара по самому низкому экрану: 1080p — 14, 1440p — 20, 4K — 24
    readonly property int maxBarFont: {
        const hs = Quickshell.screens.map(s => s.height);
        const h = hs.length ? Math.min(...hs) : 1080;
        return Math.max(12, Math.min(24, 2 * Math.floor(h / 1440 * 20 / 2)));
    }
    function reset() { data = ({}); file.setText("{}\n"); }   // всё по умолчанию
    function bar(key) { return get("bar", key) !== false; }
    // порядок модулей в правой части бара (слева направо)
    readonly property var barKeys: ["cpu", "gpu", "ram", "layout", "net", "bluetooth", "mic", "volume", "cava", "tray", "weather", "clock", "bell"]
    readonly property var order: {
        const o = (data.bar && Array.isArray(data.bar.order) ? data.bar.order : []).filter(k => barKeys.includes(k));
        const out = o.filter((k, i) => o.indexOf(k) === i);
        // новый ключ встаёт сразу за своим соседом из списка по умолчанию, а не в конец
        barKeys.forEach((k, i) => {
            if (out.includes(k)) return;
            const prev = i > 0 ? out.indexOf(barKeys[i - 1]) : -1;
            out.splice(prev + 1, 0, k);
        });
        return out;
    }
    function move(key, d) {
        const o = order.slice(), i = o.indexOf(key), j = i + d;
        if (i < 0 || j < 0 || j >= o.length) return;
        o[i] = o[j]; o[j] = key;
        set("bar", "order", o);
    }
    // группы с порядком: правая часть бара (bar) и левая (left)
    readonly property var leftKeys: ["arch", "dict", "pomo", "screen", "theme", "ws", "title"]
    function keysOf(g) { return g === "left" ? leftKeys : barKeys; }
    readonly property var leftOrder: {
        const o = (data.left && Array.isArray(data.left.order) ? data.left.order : []).filter(k => leftKeys.includes(k));
        const out = o.filter((k, i) => o.indexOf(k) === i);
        // новый ключ встаёт сразу за своим соседом из списка по умолчанию, а не в конец
        leftKeys.forEach((k, i) => {
            if (out.includes(k)) return;
            const prev = i > 0 ? out.indexOf(leftKeys[i - 1]) : -1;
            out.splice(prev + 1, 0, k);
        });
        return out;
    }
    function orderOf(g) { return g === "left" ? leftOrder : order; }
    function shown(g, key) { return get(g, key) !== false; }
    function moveIn(g, key, d) {
        const o = orderOf(g).slice(), i = o.indexOf(key), j = i + d;
        if (i < 0 || j < 0 || j >= o.length) return;
        o[i] = o[j]; o[j] = key;
        set(g, "order", o);
    }
    function launcher(key) { return get("launcher", key); }
    function fx(key) { return get("fx", key); }
    function set(sect, key, val) {
        const d = JSON.parse(JSON.stringify(data));
        if (!d[sect]) d[sect] = {};
        d[sect][key] = val;
        data = d;
        file.setText(JSON.stringify(d, null, 2) + "\n");
    }

    FileView {
        id: file
        path: Quickshell.shellDir + "/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { st.data = JSON.parse(text()) || {}; } catch (e) {} }
        onLoadFailed: setText(JSON.stringify(st.defaults, null, 2) + "\n")
    }
}
