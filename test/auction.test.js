// Compile check + clearing-price logic mirror test (no chain needed).
const fs = require('fs');
const solc = require('solc');
const src = fs.readFileSync(__dirname + '/../contracts/SealedFlapAuction.sol', 'utf8');
const out = JSON.parse(solc.compile(JSON.stringify({
  language: 'Solidity',
  sources: { 'SealedFlapAuction.sol': { content: src } },
  settings: { outputSelection: { '*': { '*': ['abi', 'evm.bytecode'] } } },
})));
const errors = (out.errors || []).filter(e => e.severity === 'error');
if (errors.length) { console.error(errors); process.exit(1); }
const names = Object.keys(out.contracts['SealedFlapAuction.sol']);
console.log('compiled:', names.join(', '));
for (const n of names) {
  const bc = out.contracts['SealedFlapAuction.sol'][n].evm.bytecode.object;
  if (!bc || bc.length < 100) { console.error('empty bytecode', n); process.exit(1); }
}

// Mirror of finalize(): uniform clearing price.
function clear(bids, slots, reserve) {
  const valid = bids.filter(b => b !== null).sort((a, b) => b - a);
  const w = Math.min(valid.length, slots);
  if (!w) return { winners: [], price: 0 };
  const price = valid.length > slots ? valid[w - 1] : reserve;
  return { winners: valid.slice(0, w), price: Math.max(price, reserve) };
}
const assert = require('assert');
assert.deepStrictEqual(clear([5, 9, 7, 1], 2, 1), { winners: [9, 7], price: 7 });
assert.deepStrictEqual(clear([5], 3, 2), { winners: [5], price: 2 });
assert.deepStrictEqual(clear([null, null], 2, 1), { winners: [], price: 0 });
assert.deepStrictEqual(clear([3, 3, 3], 2, 1), { winners: [3, 3], price: 3 });
console.log('clearing logic: 4/4 passed');
