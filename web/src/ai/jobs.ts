import type { Job, JobHandler } from '@kit';
import { app } from '../app/core';
import { jobDoc } from '../data/jobDoc';

/** Add a handler for each queued feature an app introduces. */
export function jobHandlers(): Record<string, JobHandler> {
  return {};
}

export async function mirrorJob(job: Job) {
  if (!app.state.snap.workspace || job.deviceId !== app.state.prefs.device_id) return;
  const previous = app.repo.snap().jobs.find((row) => row.id === job.id);
  await app.repo.putJob(jobDoc(job, job.id, previous, job.deviceId, new Date(job.updatedAt).toISOString()));
}
