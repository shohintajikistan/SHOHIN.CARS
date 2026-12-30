import { readFileSync } from "node:fs";

const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");
const inlineScripts = [...html.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/gi)];
if (inlineScripts.length !== 1) throw new Error(\`Expected one inline game script, found \${inlineScripts.length}\`);
const gameScript = inlineScripts[0][1];
new Function(gameScript);

if (!html.includes("https://cdn.babylonjs.com/babylon.js")) throw new Error("Babylon.js CDN script is missing");
if (/\bTHREE\s*\./.test(gameScript) || /three\.js/i.test(html)) throw new Error("Three.js reference remains in the active game");
if (!html.includes('id="renderCanvas"')) throw new Error("Babylon.js render canvas is missing");

const ids = [...html.matchAll(/\bid="([^"]+)"/g)].map(match => match[1]);
const duplicates = ids.filter((id, index) => ids.indexOf(id) !== index);
if (duplicates.length) throw new Error(\`Duplicate HTML IDs: \${[...new Set(duplicates)].join(", ")}\`);

for (const id of ["steerLeft", "right", "gas", "brake", "nitro", "distanceLeft", "start"]) {
  if (!ids.includes(id)) throw new Error(\`Required game element is missing: #\${id}\`);
}

console.log("SHOHIN.CARS source check passed: Babylon.js syntax, engine reference, canvas, unique IDs, and controls.");
