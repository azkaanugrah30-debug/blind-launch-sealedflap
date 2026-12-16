// Deploy SealedFlapFactory + one sample auction to BNB Chain Testnet (chain 97).
// Usage: PRIVATE_KEY=0x... node scripts/deploy-testnet.mjs
//    or: KEY_FILE=/path/to/key node scripts/deploy-testnet.mjs
// The key is read from env/file only and never printed.
import { readFileSync } from 'node:fs';
import solc from 'solc';
import { ethers } from 'ethers';

const RPC = process.env.BSC_TESTNET_RPC || 'https://bsc-testnet-rpc.publicnode.com';
let key = process.env.PRIVATE_KEY;
if (!key && process.env.KEY_FILE) key = readFileSync(process.env.KEY_FILE, 'utf8').trim();
if (!key) { console.error('Set PRIVATE_KEY or KEY_FILE'); process.exit(1); }
if (!key.startsWith('0x')) key = '0x' + key;

const source = readFileSync(new URL('../contracts/SealedFlapAuction.sol', import.meta.url), 'utf8');
const input = {
  language: 'Solidity',
  sources: { 'SealedFlapAuction.sol': { content: source } },
  settings: { optimizer: { enabled: true, runs: 200 }, outputSelection: { '*': { '*': ['abi', 'evm.bytecode'] } } },
};
const out = JSON.parse(solc.compile(JSON.stringify(input)));
if (out.errors?.some(e => e.severity === 'error')) {
  console.error(out.errors.map(e => e.formattedMessage).join('\n')); process.exit(1);
}
const compiled = out.contracts['SealedFlapAuction.sol'];

const provider = new ethers.JsonRpcProvider(RPC, 97);
const net = await provider.getNetwork();
if (net.chainId !== 97n) { console.error('Wrong chain', net.chainId.toString()); process.exit(1); }
const wallet = new ethers.Wallet(key, provider);
const balance = await provider.getBalance(wallet.address);
console.log('Deployer:', wallet.address);
console.log('Balance:', ethers.formatEther(balance), 'tBNB');
if (balance === 0n) {
  console.error('BLOCKER: 0 tBNB. Claim from the official faucet first: https://www.bnbchain.org/en/testnet-faucet');
  process.exit(2);
}

const factoryC = compiled.SealedFlapFactory;
const factory = await new ethers.ContractFactory(factoryC.abi, factoryC.evm.bytecode.object, wallet).deploy();
await factory.waitForDeployment();
const factoryAddr = await factory.getAddress();
console.log('SealedFlapFactory:', factoryAddr);
console.log('Explorer:', `https://testnet.bscscan.com/address/${factoryAddr}`);

// Sample auction: 3 slots, 0.01 tBNB reserve, 0.1 tBNB uniform deposit,
// 1 day commit + 1 day reveal.
const tx = await factory.createAuction(3, ethers.parseEther('0.01'), ethers.parseEther('0.1'), 86400, 86400);
const receipt = await tx.wait();
const ev = receipt.logs.map(l => { try { return factory.interface.parseLog(l); } catch { return null; } })
  .find(e => e?.name === 'AuctionCreated');
const auctionAddr = ev.args.auction;
console.log('Sample SealedFlapAuction:', auctionAddr);
console.log('Explorer:', `https://testnet.bscscan.com/address/${auctionAddr}`);

for (const [name, addr] of [['factory', factoryAddr], ['auction', auctionAddr]]) {
  const code = await provider.getCode(addr);
  console.log(name, 'code bytes:', (code.length - 2) / 2);
  if (code === '0x') { console.error(name, 'has no code!'); process.exit(1); }
}
console.log(JSON.stringify({ chainId: 97, factory: factoryAddr, auction: auctionAddr }));
