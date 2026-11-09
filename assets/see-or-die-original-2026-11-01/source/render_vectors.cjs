const fs = require('node:fs');
const path = require('node:path');
const sharp = require('C:/Users/d4nd3r/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/sharp');
const tasks = JSON.parse(fs.readFileSync(path.join(__dirname, 'svg-tasks.json'), 'utf8'));
(async () => {
  for (const task of tasks) {
    await sharp(task.source, {density: 192}).resize({width: Number(fs.readFileSync(task.source, 'utf8').match(/width="(\d+)"/)[1])}).png().toFile(task.target);
  }
  process.stdout.write(JSON.stringify({rendered: tasks.length}));
})().catch(err => { process.stderr.write(String(err)); process.exitCode = 1; });
