// The practice plan (Travis, 31 Dec 2026): a grown-up types what their child is
// working on ("R at the end of words, like car and star") and the games ask for
// it. A plan is one sound, one place in a word and a few words Sona already
// knows. It opens nothing new: no game, no speech check, no pass rule.
//
// A speech therapist's homework always wins: while it names sounds there is no
// plan. A word Sona does not know is never asked, as with homework, because
// nobody has checked how it sounds to the listener. Rachel's to change.
var nativeGoalPlan = (function () {
    var MOST = 8, SUGGESTED = 4;
    function place(sound, pos) { return pos === "mix" || Sona.posHas(sound, pos); }
    function blocked() { return Sona.homeworkSounds().length > 0; }

    // Every word this child may be asked for one sound. "mix" also leaves out
    // the words held back for ages 2 to 4 and the ones waiting on Rachel.
    // At one place, only that place's words, unless it has none for this child.
    function pool(sound, pos) {
        var all = Sona.wordsFor(sound, "mix"), seen = {};
        // "cake" is filed twice under K: the entry for the wanted place wins.
        return all.filter(function (w) { return pos === "mix" || (w.pos || "i") === pos; }).filter(function (w) {
            if (seen[w.w]) return false; seen[w.w] = 1; return true;
        });
    }

    function saved() {
        var plan = Sona.getProfile().goalPlan;
        if (!plan || typeof plan !== "object" || !Array.isArray(plan.words) || Sona.ALL_SOUNDS.indexOf(plan.sound) < 0 ||
            Sona.FAMILY_POSITIONS.indexOf(plan.pos) < 0 || blocked()) return null;
        var bank = pool(plan.sound, plan.pos);
        var words = plan.words.map(function (name) { return bank.filter(function (w) { return w.w === name; })[0]; })
            .filter(function (w) { return !!w; }).slice(0, MOST);
        return words.length ? { sound: plan.sound, pos: plan.pos, words: words } : null;
    }

    // The words for the sound being practised now. Picking another sound in
    // Settings puts the plan to sleep; picking this one again wakes it.
    function words(sound) {
        var plan = saved();
        return plan && plan.sound === String(sound || "").toUpperCase() ? plan.words : [];
    }

    // The word this charge-up asks, or null for the usual sound or step.
    // Games take turns: sound, word, sound, word. The sound comes first every
    // day until the child has earned it on its own (one target, said alone,
    // before anything else); after that a word may open the day.
    function charge(sound, pos) {
        var list = words(sound);
        if (!list.length) return null;
        var round = Sona.todayRing().n | 0, earned = Sona.rungOf(sound, pos) >= 1;
        if (round % 2 !== (earned ? 0 : 1)) return null;
        var word = list[((round >> 1) + Math.floor(Date.now() / 86400000)) % list.length];
        return { t: word.w, say: word.w, display: word.w, e: word.e, word: word.w,
            level: "word", mode: "full", pos: word.pos || "i" };
    }

    // A plan's word can sit above the step a child has earned. Saying it well
    // is a real try, but it must not skip the steps in between.
    function mayWin(sound, rung, pos) {
        var steps = Sona.ladderSteps(sound, pos), top = Math.max(Sona.rungOf(sound, pos), Sona.ladderStart());
        var at = steps.length - 1;
        for (var i = 0; i < steps.length; i++) if (steps[i] >= top) { at = i; break; }
        return rung <= steps[Math.min(steps.length - 1, at + 1)];
    }

    // The note never leaves the phone with a child's name in it.
    function withoutNames(note) {
        var text = String(note || "").slice(0, 600);
        Sona.kids().forEach(function (kid) {
            String(kid.name || "").split(/\s+/).filter(function (part) { return part.length > 1; }).forEach(function (part) {
                var safe = part.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
                text = text.replace(new RegExp("(^|[^A-Za-z\u00C0-\u024F])" + safe + "(?![A-Za-z\u00C0-\u024F])", "gi"), "$1my child");
            });
        });
        return text;
    }

    // Reads the note with no network: the sound, the place and the words.
    function read(note) {
        var text = " " + withoutNames(note).toLowerCase().replace(/[\u2018\u2019]/g, "'") + " ";
        // "says w for r": the sound to work on is the second one.
        var heard = text.replace(/(["'\/]*)\b(th|sh|ch|[a-z])\b\1\s+(?:sounds?\s+)?(?:for|instead of)\s+(?=(?:an?\s+|the\s+)?["'\/]*(?:th|sh|ch|[bcdfgjklmnprstvz])\b)/g, " ");
        var sounds = [];
        function add(s) { if (s && sounds.indexOf(s) < 0) sounds.push(s); }
        if (/\bvoiced th\b/.test(heard) && !/\b(?:un|non-?)voiced th\b/.test(heard)) add("THV");
        heard.replace(/(^|[^a-z'])(th|sh|ch|([bdfgjklmnprsvz])\3*|t)(?:'?s)?(?![a-z']*[a-z])/g, function (_, before, s) {
            var one = (s.length > 1 && s[0] === s[1] ? s[0] : s).toUpperCase();
            if (Sona.ALL_SOUNDS.indexOf(one) >= 0 && !(one === "TH" && sounds.indexOf("THV") >= 0)) add(one);
        });
        var tokens = (text.match(/[a-z']+/g) || []).map(function (t) { return t.replace(/^'+|'+$|'s$/g, ""); });
        function said(name) {
            return tokens.some(function (t) { return t === name || t === name + "s" || t === name + "es"; });
        }
        function mentioned(sound) { return pool(sound, "mix").filter(function (w) { return said(w.w); }); }
        if (!sounds.length) {
            // Only words were given: the sound most of them share. A tie goes
            // to a sound this family already picked, else we ask.
            var mine = Sona.getProfile().focusSounds || [], best = 0, top = [];
            Sona.ALL_SOUNDS.forEach(function (s) {
                var n = mentioned(s).length;
                if (n > best) { best = n; top = [s]; } else if (n && n === best) top.push(s);
            });
            if (top.length > 1) top = top.filter(function (s) { return mine.indexOf(s) >= 0; });
            if (top.length === 1) add(top[0]);
        }
        var sound = sounds[0] || "", places = [];
        [["i", /\b(?:beginning|initial|starts? (?:of|with)|starting (?:of|with)|front of|word[- ]initial)\b/],
         ["m", /\b(?:middle|medial)\b/],
         ["f", /\b(?:ends? (?:of|with|in)|ending|endings|final|at the end|last sound)\b/],
         ["b", /\b(?:blends?|clusters?)\b/],
         ["v", /\b(?:vocalic|r[- ]controlled|er sounds?)\b/]].forEach(function (rule) { if (rule[1].test(text)) places.push(rule[0]); });
        if (!sound && places.indexOf("v") >= 0) sound = "R";
        var pos = places.length > 1 ? "mix" : places[0] || "";
        // Words that were typed as a list but are not in Sona's bank yet.
        var missing = [];
        if (sound) (text.match(/\b(?:like|such as|including|words?(?: are| is)?:?)\s+[a-z',\s]+/g) || []).forEach(function (part) {
            part.split(/[^a-z']+/).forEach(function (t) {
                var known = Sona.ALL_SOUNDS.some(function (s) { return (Sona.WORDS[s] || []).some(function (w) { return w.w === t || w.w + "s" === t; }); });
                if (t.length > 2 && !known && Sona.hasSound(t, sound) && COMMON.indexOf(t) < 0 && missing.indexOf(t) < 0) missing.push(t);
            });
        });
        return { sound: sound, pos: pos, others: sounds.slice(1), missing: missing.slice(0, 4),
            words: sound ? mentioned(sound).map(function (w) { return w.w; }) : [] };
    }
    var COMMON = ("the and for are her his she they them this that these those with word words sound sounds like such really very start starts " +
        "starting beginning end ends ending middle final last first practice practicing practise working speech teacher therapist years year " +
        "old more still trouble struggles struggling struggle sometimes says saying letter letters child children kids child's works work").split(" ");

    // What the grown-up sees and can change before anything is saved. `ai` is
    // the online reader's answer, checked here like anything from outside.
    function draft(note, ai) {
        var mine = read(note), sound = ai && Sona.ALL_SOUNDS.indexOf(ai.sound) >= 0 ? ai.sound : mine.sound;
        if (!sound) return { found: false, homework: blocked() };
        var named = (ai && Array.isArray(ai.words) ? ai.words.map(String) : []).concat(sound === mine.sound ? mine.words : []);
        var pos = ai && Sona.FAMILY_POSITIONS.indexOf(ai.pos) >= 0 ? ai.pos : sound === mine.sound ? mine.pos : "";
        if (!pos) {
            // No place was given: the place their words share, else Settings' own.
            var kinds = [];
            pool(sound, "mix").forEach(function (w) { if (named.indexOf(w.w) >= 0 && kinds.indexOf(w.pos || "i") < 0) kinds.push(w.pos || "i"); });
            pos = kinds.length > 1 ? "mix" : kinds[0] || Sona.soundPos(sound);
        }
        return shape(sound, pos, named, mine.missing, mine.others.filter(function (s) { return s !== sound; }));
    }

    function shape(sound, pos, named, missing, others) {
        var asked = pos;
        if (!place(sound, pos)) pos = "i";
        // Held for a child aged 2 to 4: the start of words, and the screen says so.
        if (!pool(sound, pos).length) pos = pool(sound, "i").length ? "i" : "mix";
        var bank = pool(sound, pos), picked = [];
        named.forEach(function (name) { if (picked.length < MOST && picked.indexOf(name) < 0 && bank.some(function (w) { return w.w === name; })) picked.push(name); });
        // One word makes a dull week. Fill up to four from the same place.
        bank.forEach(function (w) { if (picked.length < SUGGESTED && picked.indexOf(w.w) < 0) picked.push(w.w); });
        return { found: true, homework: blocked(), sound: sound, soundLabel: Sona.soundLabel(sound), pos: pos,
            phrase: Sona.posPhrase(sound, pos), moved: asked !== pos, words: picked, missing: missing || [],
            others: (others || []).map(Sona.soundLabel),
            choices: bank.map(function (w) { return { word: w.w, emoji: w.e || "" }; }),
            places: Sona.FAMILY_POSITIONS.filter(function (p) { return place(sound, p) && pool(sound, p).length; })
                .map(function (p) { return { id: p, label: Sona.posInfo(p).label }; }) };
    }

    function current() {
        var plan = saved();
        return plan ? shape(plan.sound, plan.pos, plan.words.map(function (w) { return w.w; })) : { found: false, homework: blocked() };
    }

    function save(p) {
        if (blocked()) throw new Error("Homework sets the practice");
        if (Sona.ALL_SOUNDS.indexOf(p.sound) < 0 || Sona.FAMILY_POSITIONS.indexOf(p.pos) < 0 || !Array.isArray(p.words)) throw new Error("Invalid practice plan");
        var bank = pool(p.sound, p.pos).map(function (w) { return w.w; });
        var list = p.words.filter(function (w, i) { return bank.indexOf(w) >= 0 && p.words.indexOf(w) === i; });
        if (!list.length || list.length !== p.words.length || list.length > MOST) throw new Error("Invalid practice plan");
        var focus = Sona.getProfile().focusSounds || [];
        Sona.saveProfile({ goalPlan: { sound: p.sound, pos: p.pos, words: list }, wordPosition: p.pos, targetSound: p.sound,
            focusSounds: focus.indexOf(p.sound) >= 0 ? focus : focus.concat(p.sound) });
        return current();
    }

    // The sound and the place stay as they are; only the words go.
    function clear() { Sona.saveProfile({ goalPlan: null }); return current(); }

    return { words: words, charge: charge, mayWin: mayWin, withoutNames: withoutNames, draft: draft, shape: shape,
        current: current, save: save, clear: clear, saved: saved };
})();
