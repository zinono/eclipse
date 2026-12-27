// Faux Discord pour les essais : node outils/faux_discord.mjs <canal> <journal>
import net from 'node:net';
import fs from 'node:fs';
const [canal, journal] = process.argv.slice(2);
fs.writeFileSync(journal, '');
const note = (x) => fs.appendFileSync(journal, JSON.stringify(x) + '\n');
const paquet = (op, d) => { const j = Buffer.from(JSON.stringify(d)), h = Buffer.alloc(8); h.writeUInt32LE(op, 0); h.writeUInt32LE(j.length, 4); return Buffer.concat([h, j]); };
net.createServer((s) => {
  let b = Buffer.alloc(0);
  s.on('data', (x) => {
    b = Buffer.concat([b, x]);
    while (b.length >= 8 && b.length >= 8 + b.readUInt32LE(4)) {
      const op = b.readUInt32LE(0), n = b.readUInt32LE(4), d = JSON.parse(b.subarray(8, 8 + n));
      b = b.subarray(8 + n);
      if (op === 4) continue;
      note(d);
      s.write(op === 0 ? paquet(1, { cmd: 'DISPATCH', evt: 'READY', data: {} }) : paquet(1, { cmd: d.cmd, nonce: d.nonce }));
      s.write(paquet(3, { t: 1 }));
    }
  });
  s.on('close', () => note({ ferme: true }));
  s.on('error', () => {});
}).listen('\\\\.\\pipe\\discord-ipc-' + canal);
setTimeout(() => process.exit(), 60000);
