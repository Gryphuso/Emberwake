import { readFileSync, readdirSync } from "node:fs";
// Checks every quest in Questie's Forever database against the quest chains data, so a quest the window lacks, or one
// missing from its zone or dungeon, is found before a player does (1.5.41):
//   QUESTIEDB_TOC=<WoW>/_forever_/Interface/AddOns/QuestieDB/QuestieDB_Forever.toc \
//     node tools/chains/audit_questie.mjs Emberwake/Chains/Data [QuestieQuestBlacklist.lua]
// Reports: ABSENT (in Questie, not in the data), NOT IN THEIR ENTRY (listed, but not under the zone or instance Questie
// files them in; class and profession quests are expected there) and zones with no entry of their own (subzones).
const db = await import("./questie_db.mjs");
const D = process.argv[2];
const inEntry = {}, where = {}, names = {};
const entries = new Set();
const files = [...readdirSync(D+"/Forever/Generated").map(f=>D+"/Forever/Generated/"+f), D+"/Forever/Overrides.lua"];
for (const f of files) { let cur;
  const txt = readFileSync(f,"utf8");
  for (const m of txt.matchAll(/RegisterEntry\(\{ id = "([^"]+)"/g)) entries.add(m[1]);
  for (const line of txt.split("\n")) {
    let m=line.match(/^\s*ns\.AddQuests\("([^"]+)"/); if(m){cur=m[1];continue;}
    m=line.match(/^\s*\{ id = (\d+), name = "((?:[^"\\]|\\.)*)"/); if(!m) continue;
    (inEntry[cur]=inEntry[cur]||new Set()).add(+m[1]); (where[+m[1]]=where[+m[1]]||[]).push(cur); names[+m[1]]=m[2]; } }
// overrides copies
const ov = readFileSync(D+"/Forever/Overrides.lua","utf8");
for (const im of ov.matchAll(/local (?:INSTANCE_QUESTS|ALSO_IN) = \{([\s\S]*?)\n\}/g)) for (const m of im[1].matchAll(/(\w+) = \{([^}]*)\}/g)) for (const id of m[2].split(",").map(s=>+s.trim()).filter(Boolean)) (inEntry[m[1]]=inEntry[m[1]]||new Set()).add(id);
const AREA = {};
for (const f of ["Classic/Dungeons.lua","Classic/Raids.lua","Classic/Battlegrounds.lua"]) {
  for (const m of readFileSync(D+"/"+f,"utf8").matchAll(/id = "([a-z0-9_]+)",\s*name = "[^"]*", nameArea = (\d+)/g)) { AREA[+m[2]] = m[1]; entries.add(m[1]); } }
Object.assign(AREA, {3217:"z357",16842:"kds",16550:"dc",16620:"alc",16554:"bmh",16667:"sht",16732:"exw",16919:"hot",153:"rol"});
// (1.5.44) not 16544: Questie files every quest of the town of Dalaran there, also ones given and done outside the instance
for (const e of ["kds","dc","alc","bmh","sht","exw","dal","hot","rol"]) entries.add(e);
const black = new Set([...(process.argv[3] ? readFileSync(process.argv[3],"utf8") : "").matchAll(/\[(\d+)\]\s*=\s*true/g)].map(m=>+m[1]));
const ids = db.allIds("Quest"); const list = Array.isArray(ids) ? ids : Object.keys(ids);
const absent = [], notInEntry = {}, noEntry = {};
for (const raw of list) { const id=+raw; const q=db.quest(id); if(!q) continue;
  if (black.has(id)) continue;
  const z = q[17] || 0;
  if (!where[id] && !(inEntry.kds?.has(id))) { absent.push([id,q[1],z,q[5]]); continue; }
  if (z <= 0) continue;
  const e = AREA[z] || ("z"+z);
  if (!entries.has(e)) { noEntry[z]=(noEntry[z]||0)+1; continue; }
  if (!(inEntry[e] && inEntry[e].has(id))) (notInEntry[e]=notInEntry[e]||[]).push(id);
}
console.log("questie quests", list.length, "blacklisted", black.size);
console.log("ABSENT", absent.length);
const byZ={}; for (const a of absent) byZ[a[2]]=(byZ[a[2]]||0)+1; console.log(JSON.stringify(byZ));
console.log("NOT IN THEIR ENTRY", Object.values(notInEntry).reduce((a,b)=>a+b.length,0), JSON.stringify(Object.fromEntries(Object.entries(notInEntry).map(([k,v])=>[k,v.length]))));
console.log("ZONE WITH NO ENTRY", JSON.stringify(noEntry));
import { writeFileSync } from "node:fs";
writeFileSync(process.env.AUDIT_OUT || "/dev/null", JSON.stringify({absent, notInEntry, noEntry}));
