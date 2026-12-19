// Capture job for the thick fire, bolt and track pass: node thick.json.js > thick.json
const steps = [{ frames: 3 }];
const setup = (h, x, y, room, foes, more = "") => {
  let gd = `g.hero=${h}\ng.start({})\ng.first=false\ng.room=${room}\ng.next_wave()\ng.foes.clear()\ng.portals.clear()\ng.items.clear()\ng.spawn_left=0\ng.boss=false\ng.msg={}\ng.hp=99\ng.p.x=${x}\ng.p.y=${y}\n`;
  for (const [t, fx, fy, hp] of foes) gd += `g.enemy(${t}, ${fx}, ${fy}, 3)\ng.foes[-1].h=${hp}\ng.foes[-1].full=${hp}\ng.foes[-1].born=-9.0\n`;
  return gd + more;
};
const run = (name, list) => { for (const [n, k] of list) steps.push({ frames: n, shot: `${name}_${k}` }); };
// Fire trail: a dash up and off the left wall through a crowd that keeps walking into the path.
steps.push({ gd: setup(0, 300, 680, 8, [[1, 300, 470, 9], [1, 110, 330, 9], [2, 330, 320, 9], [1, 190, 560, 9], [1, 90, 470, 9], [2, 230, 250, 9]], "g.levels[14]=1\n"), frames: 4, shot: "fire_a" });
steps.push({ pull: [70, 200, true], frames: 17, shot: "fire_p" });
run("fire", [[4, "04"], [4, "08"], [6, "14"], [10, "24"], [16, "40"], [30, "70"], [40, "110"], [26, "136"]]);
// Blaze evolution: same dash, double life.
steps.push({ gd: setup(0, 300, 680, 8, [[1, 110, 330, 9], [2, 330, 320, 9], [1, 190, 560, 9]], "g.levels[14]=5\ng.levels[7]=5\ng.evolved.append(2)\n"), frames: 4, shot: "blaze_a" });
steps.push({ pull: [70, 200, true], frames: 17, shot: "blaze_p" });
run("blaze", [[16, "16"], [120, "136"]]);
// Chain lightning: the dash knocks out a weak one, the bolt jumps on through the crowd.
steps.push({ gd: setup(0, 210, 660, 8, [[1, 210, 470, 1], [1, 90, 400, 12], [1, 340, 420, 12], [2, 150, 300, 12], [1, 300, 260, 12], [1, 215, 360, 12]], "g.levels[15]=3\n"), frames: 4, shot: "bolt_a" });
steps.push({ pull: [0, 120, true], frames: 17, shot: "bolt_p" });
run("bolt", [[1, "01"], [1, "02"], [1, "03"], [2, "05"], [2, "07"], [3, "10"], [4, "14"], [6, "20"]]);
// Big train track run.
steps.push({ gd: setup(1, 300, 560, 12, [], "g.enemy(5, 100, 300, .92, true, true)\ng.foes[0].plan=\"loop\"\ng.foes[0].legs=2\n"), frames: 1, shot: "track_00" });
run("track", [[20, "20"], [20, "40"], [20, "60"], [20, "80"], [20, "100"], [30, "130"], [40, "170"], [60, "230"]]);
console.log(JSON.stringify({ seed: 5, steps }));
