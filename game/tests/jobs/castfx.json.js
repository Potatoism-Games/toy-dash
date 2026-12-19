// Capture job for the skill casts: node castfx.json.js > castfx.json
const steps = [{ frames: 3 }];
const setup = (h, x, y, foes) => {
  let gd = `g.hero=${h}\ng.start({})\ng.first=false\ng.foes.clear()\ng.portals.clear()\ng.spawn_left=0\ng.p.x=${x}\ng.p.y=${y}\n`;
  for (const [t, fx, fy] of foes) gd += `g.enemy(${t}, ${fx}, ${fy}, ${t == 2 ? 1.5 : 3})\n`;
  return gd + `for e in g.foes:\n\te.h = 3\n\te.full = 3\ng.gauge = g.skill_need()`;
};
const cast = (name, h, x, y, foes, after) => {
  steps.push({ gd: setup(h, x, y, foes), frames: 6, shot: `${name}_a` });
  steps.push({ gd: "g.use_skill()", frames: 1, shot: `${name}_c0` });
  for (const [n, k] of after) steps.push({ frames: n, shot: `${name}_c${k}` });
};
const t = [[1, 2, 2], [2, 3, 3], [3, 3, 3], [5, 4, 4], [8, 5, 5]];
// Duck: cast, armed wait, then a dash to the left (drops fall behind it).
cast("duck", 0, 300, 560, [[1, 375, 500], [1, 150, 520], [1, 90, 600], [2, 60, 300]], [[1, 1], [2, 2], [2, 3], [3, 4], [4, 5], [6, 6], [20, 7]]);
steps.push({ pull: [80, 4, true], frames: 17, shot: "duck_p0" });
steps.push({ frames: 2, shot: "duck_p1" });
steps.push({ frames: 3, shot: "duck_p2" });
steps.push({ frames: 4, shot: "duck_p3" });
// Golem: first foe up-right, then first foe up-left (mirrored, then turned).
cast("golem", 3, 210, 560, [[1, 300, 470], [1, 360, 380], [1, 250, 330], [1, 130, 330], [1, 90, 450]], [[1, 1], [1, 2], [1, 3], [2, 4], [3, 5], [4, 6], [8, 7]]);
cast("golemL", 3, 210, 560, [[1, 120, 470], [1, 60, 380], [1, 170, 330], [1, 290, 330], [1, 330, 450]], [[2, 2], [2, 4], [4, 6]]);
// The other six with the fight sheet cells and the old ring.
const rest = { bear: [1, [[1, 330, 560], [1, 100, 560], [1, 210, 420]]], plane: [2, [[1, 215, 470], [1, 140, 430]]], dino: [4, [[1, 300, 560], [1, 120, 560], [1, 210, 450]]],
  elephant: [5, [[1, 120, 430], [1, 205, 330]]], soldier: [6, [[1, 120, 450], [1, 300, 430], [2, 90, 250]]], truck: [7, [[1, 300, 520], [1, 120, 520], [1, 210, 450]]] };
for (const [name, [h, foes]] of Object.entries(rest)) cast(name, h, 210, 560, foes, [[3, 3], [4, 6], [8, 10], [12, 14]]);
console.log(JSON.stringify({ seed: 21, steps, save: { bank: 900, owned: [0, 1, 2, 3, 4, 5, 6, 7], hero: 0, best: 12, high: 54000, plays: 5 } }));
