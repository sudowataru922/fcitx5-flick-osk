"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const K = require("../KanaLogic.js");

function cellAt(cells, row, col) {
    return cells.find((c) => c.row === row && c.col === col);
}

test("iPhone-style positions: central 3x4 plus utility column", () => {
    const cells = K.allCells(false);
    assert.equal(cells.length, 16);
    const expected = [
        ["あ", "か", "さ", "⌫"],
        ["た", "な", "は", "変換\n空白"],
        ["ま", "や", "ら", "確定\n改行"],
        ["゛゜小", "わ", "、。?!", "英数\nかな"]
    ];
    for (let row = 0; row < 4; ++row)
        for (let col = 0; col < 4; ++col)
            assert.equal(cellAt(cells, row, col).label, expected[row][col],
                         `row ${row} col ${col}`);
    assert.deepEqual(K.utilityKeys.map((k) => k.action),
                     ["backspace", "space", "enter", "eisu"]);
});

test("symbol layer replaces central columns, utility column stays", () => {
    const cells = K.allCells(true);
    assert.equal(cells.length, 16);
    assert.equal(cellAt(cells, 0, 0).label, "、");
    assert.equal(cellAt(cells, 3, 2).type, "back");
    assert.equal(cellAt(cells, 0, 3).action, "backspace");
    assert.equal(cellAt(cells, 3, 3).action, "eisu");
    assert.equal(K.symbolKeys.length, 12);
});

test("flick assignments for all kana keys [tap,left,up,right,down]", () => {
    const byLabel = Object.fromEntries(K.kanaKeys.map((k) => [k.label, k]));
    assert.deepEqual(byLabel["あ"].flick, ["a", "i", "u", "e", "o"]);
    assert.deepEqual(byLabel["か"].flick, ["ka", "ki", "ku", "ke", "ko"]);
    assert.deepEqual(byLabel["さ"].flick, ["sa", "shi", "su", "se", "so"]);
    assert.deepEqual(byLabel["た"].flick, ["ta", "chi", "tsu", "te", "to"]);
    assert.deepEqual(byLabel["な"].flick, ["na", "ni", "nu", "ne", "no"]);
    assert.deepEqual(byLabel["は"].flick, ["ha", "hi", "fu", "he", "ho"]);
    assert.deepEqual(byLabel["ま"].flick, ["ma", "mi", "mu", "me", "mo"]);
    // iPhone standard for や: up ゆ, down よ, brackets left/right.
    assert.deepEqual(byLabel["や"].flick, ["ya", "(", "yu", ")", "yo"]);
    assert.deepEqual(byLabel["や"].flickLabels, ["や", "（", "ゆ", "）", "よ"]);
    assert.deepEqual(byLabel["ら"].flick, ["ra", "ri", "ru", "re", "ro"]);
    assert.deepEqual(byLabel["わ"].flick, ["wa", "wo", "nn", "-", ""]);
    assert.deepEqual(byLabel["わ"].flickLabels, ["わ", "を", "ん", "ー", "—"]);
});

test("modifier and punctuation flick tokens/labels", () => {
    assert.deepEqual(K.modifierKey.flick,
        [K.MODIFIER_CYCLE_TOKEN, K.PRE_DAKUTEN_TOKEN, K.PRE_SMALL_TOKEN,
         K.PRE_HANDAKUTEN_TOKEN, K.PRE_CANCEL_TOKEN]);
    assert.deepEqual(K.punctuationKey.flick,
        [",", ".", "?", "!", K.SYMBOL_LAYER_TOKEN]);
    assert.deepEqual(K.punctuationKey.flickLabels, ["、", "。", "？", "！", "記号"]);
});

test("layout validation passes and catches duplicates/invalid actions", () => {
    assert.deepEqual(K.validateLayout(), []);
    const dupPos = K.allCells(false).concat([
        { id: "x", type: "kana", label: "x", row: 0, col: 0,
          flick: ["x", "", "", "", ""], flickLabels: ["x", "—", "—", "—", "—"] }]);
    assert.ok(K.validateCells(dupPos).some((e) => e.includes("duplicate position")));
    const dupFlick = [
        { id: "a", type: "kana", label: "あ", row: 0, col: 0,
          flick: ["ka", "", "", "", ""], flickLabels: ["か", "—", "—", "—", "—"] },
        { id: "b", type: "kana", label: "か", row: 0, col: 1,
          flick: ["ka", "", "", "", ""], flickLabels: ["か", "—", "—", "—", "—"] }];
    assert.ok(K.validateCells(dupFlick).some((e) => e.includes("duplicate flick")));
    const badAction = [{ id: "u", type: "utility", action: "explode",
                         label: "x", row: 0, col: 3 }];
    assert.ok(K.validateCells(badAction).some((e) => e.includes("invalid action")));
});

test("pre-mode maps unchanged (dakuten/handakuten/small)", () => {
    assert.equal(K.applyPreMode("dakuten", "ka").value, "ga");
    assert.equal(K.applyPreMode("dakuten", "shi").value, "ji");
    assert.equal(K.applyPreMode("dakuten", "chi").value, "di");
    assert.equal(K.applyPreMode("dakuten", "tsu").value, "du");
    assert.equal(K.applyPreMode("dakuten", "u").value, "vu");
    assert.equal(K.applyPreMode("handakuten", "ha").value, "pa");
    assert.equal(K.applyPreMode("small", "tsu").value, "xtsu");
    assert.equal(K.applyPreMode("small", "ya").value, "xya");
    const bad = K.applyPreMode("dakuten", "na");
    assert.equal(bad.ok, false);
    assert.ok(bad.message.length > 0);
    assert.equal(K.applyPreMode("handakuten", "ka").ok, false);
    assert.equal(K.applyPreMode("", "ka").value, "ka");
});

test("post-input cycles incl. tsu/ha/u order and wrap-around", () => {
    assert.equal(K.nextInCycle("ka"), "ga");
    assert.equal(K.nextInCycle("ga"), "ka");
    assert.equal(K.nextInCycle("shi"), "ji");
    assert.equal(K.nextInCycle("chi"), "di");
    // iPhone order: つ → っ → づ → つ
    assert.equal(K.nextInCycle("tsu"), "xtsu");
    assert.equal(K.nextInCycle("xtsu"), "du");
    assert.equal(K.nextInCycle("du"), "tsu");
    // は → ば → ぱ → は
    assert.equal(K.nextInCycle("ha"), "ba");
    assert.equal(K.nextInCycle("ba"), "pa");
    assert.equal(K.nextInCycle("pa"), "ha");
    // う → ゔ → ぅ → う
    assert.equal(K.nextInCycle("u"), "vu");
    assert.equal(K.nextInCycle("vu"), "xu");
    assert.equal(K.nextInCycle("xu"), "u");
    assert.equal(K.nextInCycle("a"), "xa");
    assert.equal(K.nextInCycle("ya"), "xya");
    assert.equal(K.nextInCycle("yo"), "xyo");
    for (const none of ["na", "ma", "ra", "wa", "wo", "nn", "-", "(", ""])
        assert.equal(K.nextInCycle(none), "", none);
});

test("transform eligibility: expiry, invalidation, no-cycle, fcitx", () => {
    const t0 = 100000;
    let s = K.recordKana(K.createTransformState(), "ka", t0);
    assert.deepEqual(K.transformEligibility(s, t0 + 1000, true),
                     { eligible: true, reason: "ok", next: "ga" });
    // Exactly at the boundary is still eligible; past it is not.
    assert.equal(K.transformEligibility(s, t0 + K.TRANSFORM_EXPIRY_MS, true).eligible, true);
    assert.equal(K.transformEligibility(s, t0 + K.TRANSFORM_EXPIRY_MS + 1, true).reason,
                 "expired");
    // Fcitx5 inactive: refuse (romaji may have gone in as letters).
    assert.equal(K.transformEligibility(s, t0 + 1000, false).reason, "fcitx-inactive");
    // Invalidation clears the target.
    s = K.invalidateTransform(s);
    assert.equal(K.transformEligibility(s, t0 + 1000, true).reason, "no-last");
    // Kana without a cycle.
    const na = K.recordKana(K.createTransformState(), "na", t0);
    assert.equal(K.transformEligibility(na, t0 + 1000, true).reason, "no-cycle");
    for (const action of ["space", "enter", "backspace", "eisu",
                          "symbol", "layer-toggle", "pre-mode"])
        assert.ok(K.isInvalidatingAction(action), action);
    assert.equal(K.isInvalidatingAction("kana"), false);
});
