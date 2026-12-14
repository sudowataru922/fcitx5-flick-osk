// Kana layout and modifier logic, separated from the QML view so it can be
// unit-tested with Node (tests/) and reused if custom layouts are added later.
// No .pragma library line: QML imports this as a plain JS module and Node
// requires it as CommonJS (see the export guard at the bottom).
//
// Flick direction order everywhere: [tap, left, up, right, down].

var SYMBOL_LAYER_TOKEN = "__symbol_layer__";
var MODIFIER_CYCLE_TOKEN = "__modifier_cycle__";
var PRE_DAKUTEN_TOKEN = "__pre_dakuten__";
var PRE_SMALL_TOKEN = "__pre_small__";
var PRE_HANDAKUTEN_TOKEN = "__pre_handakuten__";
var PRE_CANCEL_TOKEN = "__pre_cancel__";

var TRANSFORM_EXPIRY_MS = 10000;

var DIRECTION_NAMES = ["タップ", "左フリック", "上フリック", "右フリック", "下フリック"];

function describeFlick(labels) {
    var parts = [];
    for (var i = 0; i < labels.length; ++i) {
        if (labels[i] && labels[i] !== "—")
            parts.push(DIRECTION_NAMES[i] + "で" + labels[i]);
    }
    return parts.join("、");
}

function kanaKey(id, label, row, col, flick, flickLabels) {
    return {
        id: id, type: "kana", label: label, row: row, col: col,
        flick: flick, flickLabels: flickLabels,
        accessibleName: label + "行",
        accessibleDescription: describeFlick(flickLabels)
    };
}

// iPhone-style 3x4 central grid. Row 3 is ゛゜小 / わ / 、。?! (see below).
var kanaKeys = [
    kanaKey("a",  "あ", 0, 0, ["a", "i", "u", "e", "o"],          ["あ", "い", "う", "え", "お"]),
    kanaKey("ka", "か", 0, 1, ["ka", "ki", "ku", "ke", "ko"],     ["か", "き", "く", "け", "こ"]),
    kanaKey("sa", "さ", 0, 2, ["sa", "shi", "su", "se", "so"],    ["さ", "し", "す", "せ", "そ"]),
    kanaKey("ta", "た", 1, 0, ["ta", "chi", "tsu", "te", "to"],   ["た", "ち", "つ", "て", "と"]),
    kanaKey("na", "な", 1, 1, ["na", "ni", "nu", "ne", "no"],     ["な", "に", "ぬ", "ね", "の"]),
    kanaKey("ha", "は", 1, 2, ["ha", "hi", "fu", "he", "ho"],     ["は", "ひ", "ふ", "へ", "ほ"]),
    kanaKey("ma", "ま", 2, 0, ["ma", "mi", "mu", "me", "mo"],     ["ま", "み", "む", "め", "も"]),
    // iPhone standard: up ゆ, down よ, left/right brackets.
    kanaKey("ya", "や", 2, 1, ["ya", "(", "yu", ")", "yo"],       ["や", "（", "ゆ", "）", "よ"]),
    kanaKey("ra", "ら", 2, 2, ["ra", "ri", "ru", "re", "ro"],     ["ら", "り", "る", "れ", "ろ"]),
    // Down (〜 on iPhone) is left unassigned: no verified JP/Mozc key event.
    kanaKey("wa", "わ", 3, 1, ["wa", "wo", "nn", "-", ""],        ["わ", "を", "ん", "ー", "—"])
];

var modifierKey = {
    id: "modifier", type: "modifier", label: "゛゜小", row: 3, col: 0,
    flick: [MODIFIER_CYCLE_TOKEN, PRE_DAKUTEN_TOKEN, PRE_SMALL_TOKEN,
            PRE_HANDAKUTEN_TOKEN, PRE_CANCEL_TOKEN],
    flickLabels: ["直前を変更", "゛先行", "小先行", "゜先行", "取消"],
    accessibleName: "濁点・半濁点・小書き",
    accessibleDescription: "タップで直前のかなを濁点・半濁点・小書きに変更、"
        + "左フリックで次の濁点、上フリックで次の小書き、右フリックで次の半濁点を先行指定、"
        + "下フリックで先行指定を取り消し"
};

var punctuationKey = {
    id: "punctuation", type: "punctuation", label: "、。?!", row: 3, col: 2,
    flick: [",", ".", "?", "!", SYMBOL_LAYER_TOKEN],
    flickLabels: ["、", "。", "？", "！", "記号"],
    accessibleName: "句読点・記号",
    accessibleDescription: "タップで、、左フリックで。、上フリックで？、右フリックで！、下フリックで記号レイヤー"
};

// Right-hand utility column (col 3), iPhone-style: delete / space / enter,
// plus 英数/かな which this OSK needs instead of a keyboard switcher.
var utilityKeys = [
    { id: "backspace", type: "utility", action: "backspace", label: "⌫",
      row: 0, col: 3, accessibleName: "1文字削除",
      accessibleDescription: "押すと1文字削除、長押しで連続削除" },
    { id: "space", type: "utility", action: "space", label: "変換\n空白",
      row: 1, col: 3, accessibleName: "変換または空白",
      accessibleDescription: "Spaceを送ります" },
    { id: "enter", type: "utility", action: "enter", label: "確定\n改行",
      row: 2, col: 3, accessibleName: "確定または改行",
      accessibleDescription: "Enterを送ります" },
    { id: "eisu", type: "utility", action: "eisu", label: "英数\nかな",
      row: 3, col: 3, accessibleName: "英数かな切替",
      accessibleDescription: "全角半角キーを送ってFcitx5を切り替えます" }
];

function symbolKey(id, label, value, row, col) {
    return { id: id, type: "symbol", label: label, value: value, row: row, col: col,
             accessibleName: label, accessibleDescription: label + "を入力" };
}

// Symbol layer replaces the central 3 columns; the utility column stays.
var symbolKeys = [
    symbolKey("sym-comma", "、", ",", 0, 0),
    symbolKey("sym-period", "。", ".", 0, 1),
    symbolKey("sym-question", "？", "?", 0, 2),
    symbolKey("sym-exclaim", "！", "!", 1, 0),
    symbolKey("sym-open-bracket", "「", "[", 1, 1),
    symbolKey("sym-close-bracket", "」", "]", 1, 2),
    symbolKey("sym-open-paren", "（", "(", 2, 0),
    symbolKey("sym-close-paren", "）", ")", 2, 1),
    symbolKey("sym-middle-dot", "・", "/", 2, 2),
    symbolKey("sym-ellipsis", "…", "...", 3, 0),
    symbolKey("sym-long-vowel", "ー", "-", 3, 1),
    { id: "sym-back", type: "back", label: "戻る", row: 3, col: 2,
      accessibleName: "かなレイヤーに戻る", accessibleDescription: "記号レイヤーを閉じます" }
];

function centralCells(symbols) {
    if (symbols)
        return symbolKeys.slice();
    var cells = kanaKeys.slice();
    cells.push(modifierKey);
    cells.push(punctuationKey);
    return cells;
}

// All 16 cells in row-major order (3 central + 1 utility per row).
function allCells(symbols) {
    var cells = centralCells(symbols).concat(utilityKeys);
    cells.sort(function (a, b) { return (a.row - b.row) || (a.col - b.col); });
    return cells;
}

// --- Modifier maps (pre-input mode) ---

var voicedMap = {
    ka: "ga", ki: "gi", ku: "gu", ke: "ge", ko: "go",
    sa: "za", shi: "ji", su: "zu", se: "ze", so: "zo",
    ta: "da", chi: "di", tsu: "du", te: "de", to: "do",
    ha: "ba", hi: "bi", fu: "bu", he: "be", ho: "bo",
    u: "vu"
};
var handakutenMap = { ha: "pa", hi: "pi", fu: "pu", he: "pe", ho: "po" };
var smallMap = {
    a: "xa", i: "xi", u: "xu", e: "xe", o: "xo",
    ya: "xya", yu: "xyu", yo: "xyo", tsu: "xtsu"
};

// mode: "dakuten" | "handakuten" | "small". Returns {ok, value, message}.
function applyPreMode(mode, value) {
    var map = mode === "dakuten" ? voicedMap
            : mode === "handakuten" ? handakutenMap
            : mode === "small" ? smallMap : null;
    if (!map)
        return { ok: true, value: value, message: "" };
    if (!map[value]) {
        return { ok: false, value: value,
                 message: mode === "small" ? "このキーに小書き文字はありません"
                                           : "このかなには濁点を付けられません" };
    }
    return { ok: true, value: map[value], message: "" };
}

// --- Post-input cycle (゛゜小 tap) ---
// Order follows iPhone: つ→っ→づ, は→ば→ぱ, う→ゔ→ぅ, then wraps to base.
var cycleGroups = [
    ["ka", "ga"], ["ki", "gi"], ["ku", "gu"], ["ke", "ge"], ["ko", "go"],
    ["sa", "za"], ["shi", "ji"], ["su", "zu"], ["se", "ze"], ["so", "zo"],
    ["ta", "da"], ["chi", "di"], ["tsu", "xtsu", "du"], ["te", "de"], ["to", "do"],
    ["ha", "ba", "pa"], ["hi", "bi", "pi"], ["fu", "bu", "pu"],
    ["he", "be", "pe"], ["ho", "bo", "po"],
    ["u", "vu", "xu"],
    ["a", "xa"], ["i", "xi"], ["e", "xe"], ["o", "xo"],
    ["ya", "xya"], ["yu", "xyu"], ["yo", "xyo"]
];

function nextInCycle(value) {
    for (var i = 0; i < cycleGroups.length; ++i) {
        var idx = cycleGroups[i].indexOf(value);
        if (idx >= 0)
            return cycleGroups[i][(idx + 1) % cycleGroups[i].length];
    }
    return "";
}

// --- Post-input transform state (pure helpers; state lives in QML) ---
// Only the last OSK-sent kana romaji is kept, in memory only. It is never
// persisted or logged, and the target app's text/preedit is never read.

function createTransformState() {
    return { lastKana: "", lastAt: 0, valid: false };
}
function recordKana(state, kana, now) {
    return { lastKana: kana, lastAt: now, valid: true };
}
function invalidateTransform(state) {
    return createTransformState();
}

var invalidatingActions = ["space", "enter", "backspace", "eisu",
                           "symbol", "layer-toggle", "pre-mode", "pre-cancel"];
function isInvalidatingAction(action) {
    return invalidatingActions.indexOf(action) >= 0;
}

// Returns {eligible, reason, next}. reason: "ok" | "no-last" | "expired" |
// "no-cycle" | "fcitx-inactive". Callers must not send Backspace unless
// eligible is true.
function transformEligibility(state, now, fcitxActive) {
    if (!state || !state.valid || !state.lastKana)
        return { eligible: false, reason: "no-last", next: "" };
    if (now - state.lastAt > TRANSFORM_EXPIRY_MS)
        return { eligible: false, reason: "expired", next: "" };
    var next = nextInCycle(state.lastKana);
    if (!next)
        return { eligible: false, reason: "no-cycle", next: "" };
    if (!fcitxActive)
        return { eligible: false, reason: "fcitx-inactive", next: "" };
    return { eligible: true, reason: "ok", next: next };
}

// --- Layout validation (for future custom layouts) ---

var validUtilityActions = ["backspace", "space", "enter", "eisu"];
var validCellTypes = ["kana", "modifier", "punctuation", "symbol", "back", "utility"];

function validateCells(cells) {
    var errors = [];
    var positions = {};
    var ids = {};
    var flickAssignments = {};
    for (var i = 0; i < cells.length; ++i) {
        var cell = cells[i];
        var pos = cell.row + "," + cell.col;
        if (positions[pos])
            errors.push("duplicate position " + pos + ": " + positions[pos] + " / " + cell.id);
        positions[pos] = cell.id;
        if (ids[cell.id])
            errors.push("duplicate id: " + cell.id);
        ids[cell.id] = true;
        if (validCellTypes.indexOf(cell.type) < 0)
            errors.push("invalid type for " + cell.id + ": " + cell.type);
        if (cell.type === "utility" && validUtilityActions.indexOf(cell.action) < 0)
            errors.push("invalid action for " + cell.id + ": " + cell.action);
        if (cell.flick) {
            if (cell.flick.length !== 5 || !cell.flickLabels || cell.flickLabels.length !== 5)
                errors.push("flick must have 5 values and 5 labels: " + cell.id);
            if (cell.type === "kana") {
                for (var d = 0; d < cell.flick.length; ++d) {
                    var v = cell.flick[d];
                    if (!v)
                        continue;
                    if (flickAssignments[v])
                        errors.push("duplicate flick assignment " + v + ": "
                                    + flickAssignments[v] + " / " + cell.id);
                    flickAssignments[v] = cell.id;
                }
            }
        }
        if (cell.type === "symbol" && !cell.value)
            errors.push("symbol without value: " + cell.id);
    }
    return errors;
}

function validateLayout() {
    return validateCells(allCells(false)).concat(validateCells(allCells(true)));
}

if (typeof module !== "undefined") {
    module.exports = {
        SYMBOL_LAYER_TOKEN: SYMBOL_LAYER_TOKEN,
        MODIFIER_CYCLE_TOKEN: MODIFIER_CYCLE_TOKEN,
        PRE_DAKUTEN_TOKEN: PRE_DAKUTEN_TOKEN,
        PRE_SMALL_TOKEN: PRE_SMALL_TOKEN,
        PRE_HANDAKUTEN_TOKEN: PRE_HANDAKUTEN_TOKEN,
        PRE_CANCEL_TOKEN: PRE_CANCEL_TOKEN,
        TRANSFORM_EXPIRY_MS: TRANSFORM_EXPIRY_MS,
        kanaKeys: kanaKeys,
        modifierKey: modifierKey,
        punctuationKey: punctuationKey,
        utilityKeys: utilityKeys,
        symbolKeys: symbolKeys,
        centralCells: centralCells,
        allCells: allCells,
        voicedMap: voicedMap,
        handakutenMap: handakutenMap,
        smallMap: smallMap,
        applyPreMode: applyPreMode,
        cycleGroups: cycleGroups,
        nextInCycle: nextInCycle,
        createTransformState: createTransformState,
        recordKana: recordKana,
        invalidateTransform: invalidateTransform,
        isInvalidatingAction: isInvalidatingAction,
        transformEligibility: transformEligibility,
        validateCells: validateCells,
        validateLayout: validateLayout
    };
}
