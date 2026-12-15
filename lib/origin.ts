/**
 * Is this request from another website? True only when the browser SAYS so:
 * an Origin that is not ours, or a Sec-Fetch-Site that is not "same-origin".
 * A request with neither header is let through (a phone's background beacon
 * may carry none; a script can forge both anyway, so the rate limit, not this,
 * is what holds a script back). app/api/tts/route.ts keeps its own copy:
 * it is loaded in a sandbox that allows only two imports.
 */
export function foreignOrigin(req: Request): boolean {
  let self = "";
  try { self = new URL(req.url).origin; } catch { /* no URL: judged by the headers alone */ }
  const origin = req.headers.get("origin");
  const site = req.headers.get("sec-fetch-site");
  // A matching Origin is the browser's own word that this page sent it. Trust
  // that over Sec-Fetch-Site: the iPhone shell's web view has posted practice
  // beacons whose Sec-Fetch-Site was not "same-origin" while Origin was still
  // this site, and the old check dropped every one of them. Setup events kept
  // arriving because they go to PostHog directly, not through this door. A
  // page on another site cannot set Origin to ours. With no Origin, a browser
  // that marks the request cross-site is still refused; a beacon that carries
  // neither header is kept (a phone's background send may have none).
  if (origin) return origin !== self;
  return Boolean(site && site !== "same-origin");
}
