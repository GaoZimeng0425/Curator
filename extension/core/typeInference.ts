// Type inference (EC-4, fd W2): a faithful TS replica of the u2
// CaptureTypeInference table for the popup badge. Display only — the inferred
// type is never sent as suggestedType; the server's own inference stays
// authoritative (both sides drift-free via pinned tests).

export type InferredType = 'article' | 'videoLink' | 'designImage' | 'techStack';

/** Mirror of u2 CaptureTypeInference.videoLinkHosts (main sites + short links). */
export const VIDEO_LINK_HOSTS = [
  'youtube.com',
  'youtu.be',
  'bilibili.com',
  'b23.tv',
  'vimeo.com',
] as const;

export function inferDisplayType(
  source: 'url' | 'imageData' | 'name',
  value: string,
): InferredType {
  switch (source) {
    case 'url':
      return matchesVideoHost(value) ? 'videoLink' : 'article';
    case 'imageData':
      return 'designImage';
    case 'name':
      return 'techStack';
  }
}

/** Host equality means the domain itself or any subdomain (u2 semantics):
 * www. and m. prefixes are the same site as the bare domain. */
function matchesVideoHost(raw: string): boolean {
  let host: string | null = null;
  try {
    host = new URL(raw).hostname.toLowerCase();
  } catch {
    return false;
  }
  if (!host) {
    return false;
  }
  return VIDEO_LINK_HOSTS.some((domain) => host === domain || host.endsWith(`.${domain}`));
}
