import { readFileSync, statfsSync } from 'node:fs';
import { get } from 'node:http';
import { setTimeout as pause } from 'node:timers/promises';

const configRoot = '/home/node/.openclaw';
const cgroup = '/sys/fs/cgroup';

function readText(path) {
  try {
    return readFileSync(path, 'utf8').trim();
  } catch {
    return null;
  }
}

function readPairs(path) {
  const text = readText(path);
  return Object.fromEntries(
    (text ? text.split('\n') : []).map((line) => {
      const [key, value] = line.split(/\s+/);
      return [key, Number(value)];
    }),
  );
}

function readBytes(path) {
  const value = readText(path);
  return /^\d+$/.test(value ?? '') ? Number(value) : null;
}

function percent(part, total) {
  return part === null || !total ? null : Math.round((100 * part) / total);
}

function checkEndpoint(path) {
  return new Promise((resolve) => {
    const url = new URL(path, 'http://127.0.0.1:18789');
    const start = performance.now();
    const request = get(url, (response) => {
      response.resume();
      resolve({
        path,
        status: response.statusCode,
        elapsedMs: Math.round(performance.now() - start),
      });
    });
    request.on('error', (error) => {
      resolve({ path, status: null, error: error.code ?? 'request_failed' });
    });
    request.setTimeout(2500, () => request.destroy(new Error('deadline')));
  });
}

function readDisk() {
  try {
    const { bsize, blocks, bfree, bavail } = statfsSync(configRoot);
    const used = blocks - bfree;
    return { availableBytes: bavail * bsize, usedPercent: percent(used, used + bavail) };
  } catch {
    return null;
  }
}

function readModel() {
  try {
    const model = JSON.parse(readText(configRoot + '/openclaw.json')).agents?.defaults?.model;
    const primary = typeof model === 'string' ? model : model?.primary;
    return /^[\w.:/-]{1,140}$/.test(primary ?? '') ? primary : null;
  } catch {
    return null;
  }
}

const timestamp = new Date().toISOString();
const cpuStart = readPairs(cgroup + '/cpu.stat').usage_usec;
const timeStart = performance.now();
const requests = Promise.all(['/healthz', '/startupz', '/readyz'].map(checkEndpoint));
await pause(250);
const cpuEnd = readPairs(cgroup + '/cpu.stat').usage_usec;
const elapsed = performance.now() - timeStart;
const cpuPercentOfOneCore = Number.isFinite(cpuStart) && Number.isFinite(cpuEnd)
  ? Math.round(((cpuEnd - cpuStart) / (elapsed * 1000)) * 100)
  : null;
const endpoints = await requests;
const usageBytes = readBytes(cgroup + '/memory.current');
const limitBytes = readBytes(cgroup + '/memory.max');
const inactiveFile = readPairs(cgroup + '/memory.stat').inactive_file;
const workingSetBytes = usageBytes === null || !Number.isFinite(inactiveFile)
  ? null
  : Math.max(usageBytes - inactiveFile, 0);
const workingSetPercent = percent(workingSetBytes, limitBytes);
const events = readPairs(cgroup + '/memory.events');
const disk = readDisk();
const notices = [];

if (endpoints.some((endpoint) => endpoint.status !== 200)) {
  notices.push('One or more gateway HTTP checks did not return 200.');
}
if (workingSetPercent !== null && workingSetPercent >= 90) {
  notices.push('Estimated container working set is at least 90% of its memory limit.');
}
if ((disk?.usedPercent ?? 0) >= 85) {
  notices.push('The mounted workspace filesystem is at least 85% used.');
}
if ((events.oom_kill ?? 0) > 0) {
  notices.push('The current container cgroup has recorded an OOM kill.');
}

console.log(JSON.stringify({
  timestamp,
  scope: 'Falcon OpenClaw gateway and mounted workspace',
  endpoints,
  primaryModel: readModel(),
  memory: {
    usageBytes,
    limitBytes,
    workingSetBytes,
    workingSetPercent,
    oomKillsSinceCgroupStart: events.oom_kill ?? null,
  },
  cpuPercentOfOneCore,
  disk,
  notices,
}, null, 2));
