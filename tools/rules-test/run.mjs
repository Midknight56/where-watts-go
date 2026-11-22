import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { mkdtempSync, readFileSync, rmdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const require = createRequire(import.meta.url);
const firebase = require.resolve('firebase-tools/lib/bin/firebase.js');
const env = { ...process.env };
if (env.JAVA_HOME) env.PATH = `${join(env.JAVA_HOME, 'bin')}${delimiter}${env.PATH}`;

function run(args, extraEnv = {}) {
  const result = spawnSync(process.execPath, args, { cwd: root, stdio: 'inherit', env: { ...env, ...extraEnv } });
  if (result.error) throw result.error;
  if (result.status === null) throw new Error(`Child process stopped with signal ${result.signal}`);
  return result.status;
}

function testRules() {
  const vitest = ['node_modules/vitest/vitest.mjs', 'run', '--config', 'tools/rules-test/vitest.config.ts'];
  const status = run(vitest);
  if (status !== 0) return status;

  const temp = mkdtempSync(join(tmpdir(), 'where-watts-go-rules-'));
  const report = join(temp, 'allow-all.json');
  try {
    const control = run([...vitest, 'tools/rules-test/rules.test.ts', '--reporter=json', '--outputFile', report], {
      RULES_FILE: join(root, 'tools', 'rules-test', 'allow-all.rules'),
    });
    if (control !== 1) throw new Error(`Expected the allow-all checks to fail with exit 1, got ${control}`);

    const { numTotalTests, testResults } = JSON.parse(readFileSync(report, 'utf8'));
    const cases = testResults.flatMap(({ assertionResults }) => assertionResults);
    const unexpected = cases.filter(({ status, failureMessages }) =>
      status !== 'failed' || !failureMessages.some((message) => message.includes('Expected request to fail, but it succeeded.')),
    );
    if (cases.length === 0 || cases.length !== numTotalTests || unexpected.length !== 0) {
      throw new Error(`Allow-all checks did not all catch a forbidden operation: ${unexpected.map(({ fullName }) => fullName).join(', ')}`);
    }
    console.log(`Allow-all control: ${cases.length}/${cases.length} rules cases failed because forbidden operations succeeded.`);
    return 0;
  } finally {
    rmSync(report, { force: true });
    rmdirSync(temp);
  }
}

process.exitCode = process.argv.includes('--inside-emulator')
  ? testRules()
  : run([firebase, 'emulators:exec', '--only', 'auth,firestore', '--project', 'demo-where-watts-go',
    'node tools/rules-test/run.mjs --inside-emulator']);
