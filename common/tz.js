.pragma library
// Часовые пояса по названию города или страны: окно календаря (bar/CityTimes.qml) и "time tokyo" в лаунчере

// чего нет в zone.tab или набирают иначе
var alias = {
    "москва": "Europe/Moscow", "питер": "Europe/Moscow", "санкт-петербург": "Europe/Moscow", "spb": "Europe/Moscow",
    "saint petersburg": "Europe/Moscow", "st petersburg": "Europe/Moscow", "киев": "Europe/Kyiv", "kiev": "Europe/Kyiv",
    "минск": "Europe/Minsk", "лондон": "Europe/London", "париж": "Europe/Paris", "берлин": "Europe/Berlin",
    "рим": "Europe/Rome", "мадрид": "Europe/Madrid", "варшава": "Europe/Warsaw", "прага": "Europe/Prague",
    "амстердам": "Europe/Amsterdam", "стамбул": "Europe/Istanbul", "istanbul": "Europe/Istanbul",
    "токио": "Asia/Tokyo", "пекин": "Asia/Shanghai", "beijing": "Asia/Shanghai", "шанхай": "Asia/Shanghai",
    "сеул": "Asia/Seoul", "дубай": "Asia/Dubai", "бангкок": "Asia/Bangkok", "сингапур": "Asia/Singapore",
    "дели": "Asia/Kolkata", "delhi": "Asia/Kolkata", "new delhi": "Asia/Kolkata", "mumbai": "Asia/Kolkata",
    "india": "Asia/Kolkata", "екатеринбург": "Asia/Yekaterinburg", "новосибирск": "Asia/Novosibirsk",
    "владивосток": "Asia/Vladivostok", "алматы": "Asia/Almaty", "ташкент": "Asia/Tashkent", "тбилиси": "Asia/Tbilisi",
    "ереван": "Asia/Yerevan", "баку": "Asia/Baku", "нью-йорк": "America/New_York", "нью йорк": "America/New_York",
    "nyc": "America/New_York", "washington": "America/New_York", "вашингтон": "America/New_York",
    "лос-анджелес": "America/Los_Angeles", "la": "America/Los_Angeles", "san francisco": "America/Los_Angeles",
    "sf": "America/Los_Angeles", "seattle": "America/Los_Angeles", "чикаго": "America/Chicago",
    "торонто": "America/Toronto", "сидней": "Australia/Sydney", "utc": "UTC", "gmt": "UTC"
};

function low(s) { return String(s || "").trim().toLowerCase().replace(/ё/g, "е"); }
function cap(s) { return s.length < 4 ? s.toUpperCase() : s.replace(/(^|[\s-])(\S)/g, function (m, a, b) { return a + b.toUpperCase(); }); }

// zone.tab и iso3166.tab -> [{ name, country, zone }]
function parse(tab, iso) {
    var cc = {}, out = [];
    String(iso || "").split("\n").forEach(function (l) { if (l && l[0] !== "#") { var p = l.split("\t"); cc[p[0]] = p[1]; } });
    String(tab || "").split("\n").forEach(function (l) {
        if (!l || l[0] === "#") return;
        var p = l.split("\t");
        if (p[2]) out.push({ name: p[2].split("/").pop().replace(/_/g, " "), country: cc[p[0]] || "", zone: p[2] });
    });
    return out;
}
// город с начала названия, потом страна
function find(list, q, max) {
    q = low(q);
    if (!q) return [];
    var out = [];
    if (alias[q]) out.push({ name: cap(q), country: "", zone: alias[q] });
    if (q.length > 1) {
        out = out.concat(list.filter(function (z) { return low(z.name).indexOf(q) === 0; }));
        out = out.concat(list.filter(function (z) { return low(z.country).indexOf(q) === 0; }));
    }
    return uniq(out).slice(0, max || 5);
}
// одно место один раз
function uniq(list) { return list.filter(function (a, i) { return list.findIndex(function (b) { return low(b.name) === low(a.name) && b.zone === a.zone; }) === i; }); }
// ответ geocoding-api.open-meteo.com; деревни-тёзки только мешают, если есть крупное место
function geo(d) {
    var r = (d && d.results || []).filter(function (x) { return x.timezone; }), big = r.some(function (x) { return (x.population || 0) > 50000; });
    return uniq(r.filter(function (x) { return !big || (x.population || 0) > 20000; }).map(function (x) { return { name: x.name, country: x.country && x.country !== x.name ? x.country : "", zone: x.timezone }; }));
}
// "+0530" -> 330
function offset(s) { var m = String(s).match(/^([+-])(\d\d)(\d\d)$/); return m ? (m[1] === "-" ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3])) : 0; }
function diff(m) { var a = Math.abs(m); return (m < 0 ? "-" : "+") + Math.floor(a / 60) + (a % 60 ? ":" + (a % 60 < 10 ? "0" : "") + a % 60 : "") + "h"; }
