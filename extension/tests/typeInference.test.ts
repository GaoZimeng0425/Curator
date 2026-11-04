import { describe, expect, it } from 'vitest';
import { VIDEO_LINK_HOSTS, inferDisplayType } from '../core/typeInference';

// The TS replica is display-only (fd W2): it must match the u2 table exactly
// and never gets sent as suggestedType — the server stays authoritative.
describe('typeInference (u2 rule replica, display only)', () => {
  it('infers videoLink for video domains', () => {
    expect(inferDisplayType('url', 'https://www.youtube.com/watch?v=abc')).toBe('videoLink');
    expect(inferDisplayType('url', 'https://vimeo.com/12345')).toBe('videoLink');
  });

  it('infers videoLink for subdomains (m.bilibili.com, mobile.youtube.com)', () => {
    expect(inferDisplayType('url', 'https://m.bilibili.com/video/BV1xx')).toBe('videoLink');
    expect(inferDisplayType('url', 'https://mobile.youtube.com/watch?v=abc')).toBe('videoLink');
  });

  it('infers videoLink for short-link hosts (youtu.be, b23.tv)', () => {
    expect(inferDisplayType('url', 'https://youtu.be/abc123')).toBe('videoLink');
    expect(inferDisplayType('url', 'https://b23.tv/xyz')).toBe('videoLink');
  });

  it('defaults to article for ordinary URLs', () => {
    expect(inferDisplayType('url', 'https://example.com/post/1')).toBe('article');
    expect(inferDisplayType('url', 'https://blog.example.com/deep/path')).toBe('article');
  });

  it('falls back to article when the URL cannot be parsed', () => {
    expect(inferDisplayType('url', 'not a url')).toBe('article');
    expect(inferDisplayType('url', '')).toBe('article');
  });

  it('maps imageData to designImage and name to techStack (u2 table)', () => {
    expect(inferDisplayType('imageData', 'shot.png')).toBe('designImage');
    expect(inferDisplayType('name', 'Swift 全家桶')).toBe('techStack');
  });

  it('pins the video host list to the u2 source of truth', () => {
    // 复刻保真：u2 CaptureTypeInference.videoLinkHosts 的镜像，增删必须双向同步。
    expect([...VIDEO_LINK_HOSTS].sort()).toEqual(
      ['b23.tv', 'bilibili.com', 'vimeo.com', 'youtube.com', 'youtu.be'].sort(),
    );
  });
});
