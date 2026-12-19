// Capture job, no-ring pass: node castfx2.json.js > castfx2.json
const steps = [{ frames: 3 }];
const setup = (h, x, y, foes, more = "") => {
  let gd = `g.hero=${h}\ng.start({})\ng.first=false\ng.foes.clear()\ng.portals.clear()\ng.spawn_left=0\ng.p.x=${x}\ng.p.y=${y}\n${more}`;
  for (const [t, fx, fy] of foes) gd += `g.enemy(${t}, ${fx}, ${fy}, ${t == 2 ? 1.5 : 3})\n`;
  return gd + `for e in g.foes:\n\te.h = 3\n\te.full = 3\ng.gauge = g.skill_need()`;
};
const cast = (name, h, x, y, foes, after) => {
  steps.push({ gd: setup(h, x, y, foes), frames: 6, shot: `${name}_a` });
  steps.push({ gd: "g.use_skill()", frames: 1, shot: `${name}_c0` });
  for (const [n, k] of after) steps.push({ frames: n, shot: `${name}_c${k}` });
};
cast("duck", 0, 300, 560, [[1, 375, 500], [1, 150, 520], [1, 90, 600], [2, 60, 300]], [[2, 2], [2, 4], [3, 7], [5, 12], [20, 32]]);
steps.push({ pull: [80, 4, true], frames: 17, shot: "duck_p0" });
steps.push({ frames: 3, shot: "duck_p1" });
steps.push({ frames: 4, shot: "duck_p2" });
steps.push({ frames: 4, shot: "duck_p3" });
steps.push({ frames: 10, shot: "duck_p4" });
cast("golem", 3, 210, 560, [[1, 300, 470], [1, 360, 380], [1, 250, 330], [1, 130, 330], [1, 90, 450]], [[2, 2], [2, 4], [3, 7], [5, 12]]);
cast("plane", 2, 210, 560, [[1, 215, 470], [1, 140, 430]], [[3, 3], [20, 23]]);
cast("dino", 4, 210, 560, [[1, 300, 560], [1, 120, 560], [1, 210, 450]], [[2, 2], [3, 5], [4, 9], [6, 15]]);
cast("truck", 7, 210, 560, [[1, 300, 520], [1, 120, 520], [1, 210, 450]], [[3, 3], [4, 7], [5, 12]]);
// Augment fallback: 도탄 (levels[0]) shock off the left wall, with no wall strip.
steps.push({ gd: setup(1, 120, 560, [[1, 60, 520], [1, 70, 620]], "g.levels[0] = 3\n") + "\ng.gauge = 0", frames: 4, shot: "wall_a" });
steps.push({ pull: [80, 0, true], frames: 18, shot: "wall_0" });
steps.push({ frames: 2, shot: "wall_1" });
steps.push({ frames: 3, shot: "wall_2" });
steps.push({ frames: 4, shot: "wall_3" });
steps.push({ frames: 5, shot: "wall_4" });
console.log(JSON.stringify({ seed: 21, steps, save: { bank: 900, owned: [0, 1, 2, 3, 4, 5, 6, 7], hero: 0, best: 12, high: 54000, plays: 5 } }));
