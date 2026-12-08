import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const REPO = 'marcusdhaynes/Enumu';
const OWNER = 'marcusdhaynes';
const APP = 'com.somniel.enumu';
const FULL_SHA = /^[a-f0-9]{40}$/;
const INTENT_PATH = /^\.github\/release-intents\/(v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))\.json$/;

export function verifyOwnerMerge(pr, sha) {
  assert.match(sha, FULL_SHA, 'full intent commit SHA');
  assert.equal(pr?.merged, true, 'only a merged pull request is an approval');
  assert.equal(pr.merge_commit_sha, sha, 'pull request merged this exact intent commit');
  assert.equal(pr.base?.repo?.full_name, REPO, 'official target repo');
  assert.equal(pr.base?.ref, 'main', 'only the primary branch');
  assert.equal(pr.head?.repo?.full_name, REPO, 'same-repository pull request only');
  assert.equal(pr.merged_by?.login, OWNER, 'the repository owner must merge the intent');
}

export function verifyReleaseIntent({ cwd = process.cwd(), env, event }) {
  const git = (...args) => execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore','pipe','pipe'] });
  assert.equal(env.repository, REPO, 'official workflow repository only');
  assert.equal(env.eventName, 'push', 'push only');
  assert.equal(env.ref, 'refs/heads/main', 'main only');
  assert.equal(event.repository?.full_name, REPO, 'official event repository only');
  assert.equal(event.ref, env.ref, 'matching event ref');
  assert.equal(event.created, false, 'existing main branch only');
  assert.equal(event.deleted, false, 'no deletion');
  assert.equal(event.forced, false, 'no force push');
  assert.match(event.before, FULL_SHA, 'full source SHA');
  assert.match(event.after, FULL_SHA, 'full intent SHA');
  assert.notEqual(event.before, event.after, 'new main update');
  assert.equal(event.after, env.sha, 'exact GitHub event commit');
  assert.equal(git('rev-parse','HEAD').trim(), env.sha, 'exact checkout');
  assert.equal(git('rev-parse', env.sha + '^1').trim(), event.before, 'one main update only');
  git('merge-base', '--is-ancestor', env.sha, 'refs/remotes/origin/main');

  const diff = git('diff','--name-status','--no-renames','-z',event.before,event.after,'--').split('\0');
  assert.equal(diff.length, 3, 'exactly one changed path');
  assert.equal(diff[0], 'A', 'new intent file only');
  assert.equal(diff[2], '', 'complete Git diff entry');
  const path = diff[1], tag = INTENT_PATH.exec(path)?.[1];
  assert.ok(tag, 'versioned intent path');
  const refPath = event.after + ':' + path;
  assert.match(git('ls-tree',event.after,'--',path), /^100644 blob [a-f0-9]{40}\t/, 'regular non-executable intent file');
  const size = Number(git('cat-file','-s',refPath).trim());
  assert.ok(Number.isSafeInteger(size) && size > 0 && size <= 4096, 'small intent file');
  const raw = git('show',refPath);
  const intent = JSON.parse(raw);
  assert.deepEqual(Object.keys(intent).sort(), ['appId','artifact','schema','sourceSha','sourceTree','version'], 'exact fields');
  assert.equal(raw,JSON.stringify(intent,null,2)+'\n','canonical two-space JSON with no duplicate keys');
  assert.equal(intent.schema, 1, 'intent schema');
  assert.equal(intent.appId, APP, 'exact app identity');
  assert.equal(intent.version, tag.slice(1), 'exact filename and manifest version');
  assert.equal(intent.artifact, 'Enumu_' + intent.version + '_amd64.deb', 'Linux x64 Debian package only');
  assert.equal(intent.sourceSha,event.before,'exact previous main commit');
  assert.match(intent.sourceTree,FULL_SHA,'full tree SHA');
  assert.equal(intent.sourceTree,git('rev-parse',event.before+'^{tree}').trim(),'exact previous main tree');
  return { tag, sourceSha: intent.sourceSha, sourceTree: intent.sourceTree };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { GITHUB_EVENT_PATH, GITHUB_REPOSITORY, GITHUB_EVENT_NAME, GITHUB_REF, GITHUB_SHA } = process.env;
  if (process.argv[2] === '--verify-pr') {
    verifyOwnerMerge(JSON.parse(readFileSync(process.argv[3], 'utf8')), GITHUB_SHA);
  } else {
    const event = JSON.parse(readFileSync(GITHUB_EVENT_PATH,'utf8'));
    const env = { repository: GITHUB_REPOSITORY, eventName: GITHUB_EVENT_NAME, ref: GITHUB_REF, sha: GITHUB_SHA };
    process.stdout.write(JSON.stringify(verifyReleaseIntent({event,env}))+'\n');
  }
}
