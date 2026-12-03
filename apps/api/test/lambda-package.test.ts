import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { describe, expect, it } from 'vitest';

const apiRoot = join(import.meta.dirname, '..');
const zipPath = join(apiRoot, 'dist', 'lambda-package', 'lambda.zip');

function buildAndHash(): string {
  execFileSync(process.execPath, [join(apiRoot, 'scripts', 'package-lambda.mjs')], {
    cwd: apiRoot,
    stdio: 'pipe',
  });
  return createHash('sha256').update(readFileSync(zipPath)).digest('hex');
}

describe('Lambda package', () => {
  it('builds the same zip from the same code', { timeout: 60_000 }, () => {
    const first = buildAndHash();
    const second = buildAndHash();

    expect(first).toMatch(/^[0-9a-f]{64}$/);
    expect(second).toBe(first);
  });

  it('stores one bundle entry with a fixed timestamp', () => {
    buildAndHash();
    const zip = readFileSync(zipPath);

    expect(zip.readUInt32LE(0)).toBe(0x04034b50);
    expect(zip.readUInt16LE(8)).toBe(0); // stored, not compressed
    expect(zip.readUInt16LE(10)).toBe(0); // 00:00:00
    expect(zip.readUInt16LE(12)).toBe((1 << 5) | 1); // 1980-01-01
    expect(zip.subarray(30, 30 + 9).toString()).toBe('index.mjs');
  });
});
