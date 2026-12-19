// node tests/jobs/skills.json.js > tests/jobs/skills.json : capture job for the hero skills
const steps = [{ frames: 3 }];
const names = ["duck", "bear", "plane", "golem", "dino", "elephant", "soldier", "truck"];
const foes = {
  0: [[1, 375, 500], [1, 378, 610], [1, 150, 520], [1, 90, 600], [2, 60, 300]],
  1: [[1, 330, 560], [1, 100, 560], [1, 210, 420], [1, 300, 450], [1, 130, 660], [2, 300, 670]],
  2: [[1, 215, 470], [1, 200, 400], [1, 220, 330], [1, 200, 260], [1, 140, 430], [1, 280, 360]],
  3: [[1, 300, 520], [1, 360, 420], [1, 250, 360], [1, 130, 330], [1, 90, 450], [1, 150, 620], [2, 340, 250]],
  4: [[1, 300, 560], [1, 120, 560], [1, 210, 450], [1, 270, 650], [1, 140, 650], [2, 330, 300]],
  5: [[1, 210, 430], [1, 205, 330], [2, 215, 240], [1, 100, 300], [2, 330, 480]],
  6: [[1, 210, 330], [2, 90, 250], [2, 330, 250], [1, 120, 450], [1, 300, 430]],
  7: [[1, 300, 520], [1, 120, 520], [1, 210, 450], [1, 280, 640], [2, 90, 260], [2, 330, 260]],
};
const pulls = { 0: [-80, 4, true], 2: [0, 70, true] };
const at = { 0: [300, 560] };
for (let h = 0; h < 8; h++) {
  let gd = `g.hero=${h}\ng.start({})\ng.first=false\ng.foes.clear()\ng.portals.clear()\ng.spawn_left=0\ng.p.x=${(at[h]||[210])[0]}\ng.p.y=${(at[h]||[0,560])[1]}\n`;
  for (const [t, x, y] of foes[h]) gd += `g.enemy(${t}, ${x}, ${y}, ${t == 2 ? 1.5 : 3})\n`;
  gd += `for e in g.foes:\n\te.h = 3\n\te.full = 3\ng.gauge = g.skill_need() * .55`;
  steps.push({ gd, frames: 4, shot: `${names[h]}_0` });
  steps.push({ gd: "g.gauge = g.skill_need()", frames: 8, shot: `${names[h]}_1` });
  steps.push({ gd: "g.use_skill()", frames: 2, shot: `${names[h]}_2` });
  if (pulls[h]) {
    steps.push({ pull: pulls[h], frames: 20, shot: `${names[h]}_3` });
    steps.push({ frames: 3, shot: `${names[h]}_4` });
    steps.push({ frames: 4, shot: `${names[h]}_5` });
    steps.push({ frames: 30, shot: `${names[h]}_6` });
  } else {
    steps.push({ frames: 5, shot: `${names[h]}_3` });
    steps.push({ frames: 8, shot: `${names[h]}_4` });
    steps.push({ frames: 14, shot: `${names[h]}_5` });
    steps.push({ frames: 30, shot: `${names[h]}_6` });
  }
}
steps.push({ gd: "g.mode=\"home\"\ng.hero=6", frames: 3, shot: "home_soldier" });
steps.push({ gd: "g.mastery[3]=470\ng.hero=3\ng.open_shop()", frames: 3, shot: "shop_golem" });
steps.push({ gd: "g.hero=0\ng.toast=\"\"", frames: 3, shot: "shop_duck" });
steps.push({ gd: "g.owned=[0,1,2,3,4,5,6]\ng.select(7)", frames: 3, shot: "buy_truck" });
steps.push({ gd: "g._cancel_buy()\ng.select(5)", frames: 3, shot: "shop_toast" });
steps.push({ gd: "g.close_shop()\ng.hero=4\ng.start({})\ng.first=false\ng.gauge=g.skill_need()\ng.pause()", frames: 3, shot: "pause_dino" });
console.log(JSON.stringify({ seed: 21, steps, save: { bank: 900, owned: [0, 1, 2, 3, 4, 5, 6, 7], hero: 0, best: 12, high: 54000, plays: 5 } }));
