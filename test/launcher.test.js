// Compile + interface checks for SealedLauncher pair (no chain needed).
import { readFileSync } from 'node:fs';
import solc from 'solc';
const src = readFileSync(new URL('../contracts/SealedLauncher.sol', import.meta.url), 'utf8');
const out = JSON.parse(solc.compile(JSON.stringify({
  language: 'Solidity', sources: { 'SealedLauncher.sol': { content: src } },
  settings: { optimizer: { enabled: true, runs: 200 }, outputSelection: { '*': { '*': ['abi', 'evm.bytecode'] } } },
})));
const errs = (out.errors || []).filter(e => e.severity === 'error');
if (errs.length) { console.error(errs.map(e => e.formattedMessage).join('\n')); process.exit(1); }
const c = out.contracts['SealedLauncher.sol'];
for (const n of ['SealedLauncher', 'SealedLauncherFactory']) {
  const bytes = c[n].evm.bytecode.object.length / 2;
  console.log(n, 'bytecode bytes:', bytes);
  if (!bytes) process.exit(1);
}
const fns = n => c[n].abi.filter(x => x.type === 'function').map(x => x.name);
const need = {
  SealedLauncherFactory: ['newLauncher', 'factorySpecVersion', 'launcherDataSchema', 'upgradeVaultImplementation'],
  SealedLauncher: ['description', 'commit', 'reveal', 'finalize', 'withdrawRefund', 'launch', 'initializeDistribution', 'claimTokens', 'bidderCount', 'phase'],
};
for (const [n, list] of Object.entries(need)) for (const f of list)
  if (!fns(n).includes(f)) { console.error('missing', n, f); process.exit(1); }
console.log('launcher interface: OK');
