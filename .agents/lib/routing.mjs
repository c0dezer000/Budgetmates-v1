// When each role is used, worked out by the workspace from the role's own words and the project's
// map, and kept in .agents/routing.json (generated: never edit it). The CI gate and the card runner
// read it, so nobody has to name an agent on a card or a PR.
//
//   { "basis": "<map commit>", "roles": { "<role>": { "use": "build" | "review" | "plan" | "fixed",
//       "paths": ["src/payouts/**", ...], "classes": ["major"], "why": [...], "probation": true } } }
//
// A reviewer on probation reviews and comments, but its verdict does not block a merge yet.
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { matchesAny } from './glob.mjs';

/** Review contexts the rulebook already has, and the role that posts each. */
export const REVIEW_CONTEXTS = { 'review/qa': 'qa-lead', 'review/security': 'security-reviewer', 'review/design': 'design-reviewer', 'review/db': 'db-admin' };
export const contextFor = (role) => Object.entries(REVIEW_CONTEXTS).find(([, r]) => r === role)?.[0] ?? `review/${role}`;
export const roleForContext = (context) => REVIEW_CONTEXTS[context] ?? String(context).replace(/^review\//, '');

export function loadRouting(root) {
  const f = join(root, '.agents', 'routing.json');
  if (!existsSync(f)) return null;
  try {
    return JSON.parse(readFileSync(f, 'utf8'));
  } catch {
    return null;
  }
}

const hits = (files, r) => files.some((f) => matchesAny(f, r.paths ?? []));
const fits = (cls, r) => !r.classes?.length || r.classes.includes(cls);

/** The reviews the routing adds for these files: required ones, and advisory ones (probation). */
export function routedReviews(cls, files, routing, { off = [] } = {}) {
  const required = new Set();
  const advisory = new Set();
  for (const [role, r] of Object.entries(routing?.roles ?? {})) {
    if (r.use !== 'review' || off.includes(role) || !fits(cls, r) || !hits(files, r)) continue;
    (r.probation ? advisory : required).add(contextFor(role));
  }
  return { required: [...required].sort(), advisory: [...advisory].filter((c) => !required.has(c)).sort() };
}

/**
 * The builder for a card's files: the role whose paths cover the most of them, the narrower paths
 * winning a tie. Null when none claims them, so the default builder (implementer) takes the card.
 */
export function routedBuilder(files, routing, { off = [] } = {}) {
  let best = null;
  for (const [role, r] of Object.entries(routing?.roles ?? {})) {
    if (r.use !== 'build' || off.includes(role) || !files.length) continue;
    const covered = files.filter((f) => matchesAny(f, r.paths ?? [])).length;
    if (!covered || covered < files.length / 2) continue;
    const width = (r.paths ?? []).reduce((n, p) => n + (p.includes('**') ? 2 : 1), 0);
    if (!best || covered > best.covered || (covered === best.covered && width < best.width)) best = { role, covered, width };
  }
  return best?.role ?? null;
}

/** Planning roles for a card: they write a short report before the build (advisory). */
export function routedPlanners(cls, files, routing, { off = [] } = {}) {
  return Object.entries(routing?.roles ?? {})
    .filter(([role, r]) => r.use === 'plan' && !off.includes(role) && fits(cls, r) && (!r.paths?.length || hits(files, r)))
    .map(([role]) => role)
    .sort();
}
