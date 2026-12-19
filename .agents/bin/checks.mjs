#!/usr/bin/env node
// The project's own checks, the same everywhere: CI, the card runner and Go live.
//
//   node .agents/bin/checks.mjs            run every check (CI)
//   node .agents/bin/checks.mjs --local    skip checks marked "ci only" (install, build)
//   node .agents/bin/checks.mjs --list     print them
//
// The list is .agents/policy.json "workflow.checks", fitted to the project's stack on the console's
// Onboarding screen. Without it: npm run lint, typecheck and test when package.json has them.
// One summary line per check; the tail of the output only for a check that fails.
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import {resolvePlan,strict} from '../lib/mobile.mjs';
const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const args = process.argv.slice(2);
const local = args.includes('--local');

export function projectChecks(dir = root) {
  let policy = null;
  try {
    policy = JSON.parse(readFileSync(join(dir, '.agents', 'policy.json'), 'utf8'));
  } catch {
    /* no policy */
  }
  if (Array.isArray(policy?.workflow?.checks)) return policy.workflow.checks;
  let pkg = null;
  try {
    pkg = JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8'));
  } catch {
    /* no package.json */
  }
  const s = pkg?.scripts ?? {};
  return [
    s.lint && { name: 'lint', run: 'npm run lint' },
    s.typecheck && { name: 'typecheck', run: 'npm run typecheck' },
    s.test && { name: 'test', run: 'npm test' },
  ].filter(Boolean);
}

function main() {
  const policy=JSON.parse(readFileSync(join(root,'.agents','policy.json'),'utf8'));
  const plan=resolvePlan(root,policy);
  const custom=projectChecks();
  if(policy.workflow?.checks!==undefined&&!Array.isArray(policy.workflow.checks))plan.errors.push('Malformed workflow checks');
  if(!Array.isArray(custom)||custom.some(c=>!c?.name||typeof c.run!=='string'||!c.run.trim()))plan.errors.push('Invalid saved checks');
  if(plan.errors.length){console.error(plan.errors.join('\n'));process.exitCode=1;return}
  if(args.includes('--validate'))return;
  const all=[...plan.checks,...custom];
  if(local&&strict(policy))console.log('Pending CI for this revision: mobile-android, mobile-ios, '+all.filter(c=>c.ciOnly).map(c=>c.name).join(', '));
  const checks=all.filter(c=>!(local&&c.ciOnly));
  if (args.includes('--list')) {
    for (const c of checks) console.log(`${c.name}${c.ciOnly ? ' (ci only)' : ''}: ${c.run??[c.cmd,...c.args].join(" ")}`);
    return;
  }
  if (!checks.length) {
    console.log('checks: none set (Onboarding > Fit the workflow)');
    return;
  }
  let failed = 0;
  for (const c of checks) {
    const started = Date.now();
    const native=plan.checks.includes(c);
    if(!native&&c.run==='node .agents/bin/checks.mjs --validate'){
      console.log('ok    workflow validated');continue;
    }
    const shell=!native||process.platform==='win32'&&c.cmd!=='node';
    const argv=native?c.args:[];
    const r = spawnSync(native?c.cmd:c.run,argv,{cwd:native?join(root,c.dir):root,shell, encoding: 'utf8', timeout: (c.timeoutMin ?? 20) * 60 * 1000, env: { ...process.env, CI: process.env.CI ?? (local ? '' : 'true') } });
    if(r.error?.code==='ENOENT')console.error('Missing executable: '+c.cmd+'. Install the project toolchain and retry.');
    const secs = Math.round((Date.now() - started) / 1000);
    if (r.status === 0) console.log(`ok    ${c.name} (${secs}s)`);
    else {
      failed++;
      console.log(`FAIL  ${c.name} (${secs}s): ${c.run??c.cmd} ${r.error?.message??""}`);
      console.log(`${r.stdout ?? ''}${r.stderr ?? ''}${r.error ? r.error.message : ''}`.trim().split('\n').slice(-25).map((l) => `      ${l}`).join('\n'));
    }
  }
  console.log(failed ? `checks: ${failed} of ${checks.length} failed` : `checks: all ${checks.length} passed`);
  if (failed) process.exitCode = 1;
}

if (process.argv[1] && process.argv[1].endsWith('checks.mjs')) main();
