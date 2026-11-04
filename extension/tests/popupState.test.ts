import { describe, expect, it } from 'vitest';
import {
  SUCCESS_AUTOCLOSE_MS,
  ariaLiveTextKey,
  initialPopupState,
  statusTextKey,
  transition,
  type PopupState,
} from '../core/popupState';

describe('popup state machine transitions (EC-1, NFR2.4)', () => {
  it('starts idle with unknown health and zero async dependency', () => {
    // The popup renders instantly from tab metadata; nothing is awaited first.
    expect(initialPopupState()).toEqual({ phase: 'idle', health: 'unknown' });
  });

  it('idle --capture--> submitting', () => {
    const state = transition(initialPopupState(), { type: 'capture' });
    expect(state.phase).toBe('submitting');
  });

  it('submitting --result--> success carrying the outcome for copy selection', () => {
    const submitting = transition(initialPopupState(), { type: 'capture' });
    const created = transition(submitting, { type: 'result', outcome: 'created' });
    const existing = transition(submitting, { type: 'result', outcome: 'existing' });
    expect(created).toMatchObject({ phase: 'success', outcome: 'created' });
    expect(existing).toMatchObject({ phase: 'success', outcome: 'existing' });
  });

  it('success text distinguishes 已入库 / 已在库 (W2)', () => {
    const submitting = transition(initialPopupState(), { type: 'capture' });
    const created = transition(submitting, { type: 'result', outcome: 'created' });
    const existing = transition(submitting, { type: 'result', outcome: 'existing' });
    expect(statusTextKey(created)).not.toBe(statusTextKey(existing));
    expect(statusTextKey(created)).toContain('created');
    expect(statusTextKey(existing)).toContain('existing');
  });

  it('pins the 1s success stay before auto-close (fd R-08)', () => {
    expect(SUCCESS_AUTOCLOSE_MS).toBe(1000);
  });

  it('success --autoCloseElapsed--> closed; other phases absorb the timer event', () => {
    const submitting = transition(initialPopupState(), { type: 'capture' });
    const success = transition(submitting, { type: 'result', outcome: 'created' });
    expect(transition(success, { type: 'autoCloseElapsed' }).phase).toBe('closed');
    expect(transition(submitting, { type: 'autoCloseElapsed' }).phase).toBe('submitting');
    expect(transition(initialPopupState(), { type: 'autoCloseElapsed' }).phase).toBe('idle');
  });

  it('covers all five failure reasons with distinct text keys (fd error matrix)', () => {
    const submitting = transition(initialPopupState(), { type: 'capture' });
    const cases = [
      transition(submitting, { type: 'error', reason: 'unauthorized' }),
      transition(submitting, { type: 'error', reason: 'serverError' }),
      transition(submitting, { type: 'error', reason: 'timeout' }),
      transition(submitting, { type: 'unreachable' }),
      transition(submitting, { type: 'unpaired' }),
    ] as PopupState[];
    expect(cases.map((state) => state.phase)).toEqual([
      'failed',
      'failed',
      'failed',
      'failed',
      'failed',
    ]);
    expect(cases.map((state) => state.failureReason)).toEqual([
      'unauthorized',
      'serverError',
      'timeout',
      'unreachable',
      'unpaired',
    ]);
    const keys = new Set(cases.map((state) => statusTextKey(state)));
    expect(keys.size).toBe(5);
  });

  it('failed --capture--> submitting: manual retry stays armed (W4 matrix)', () => {
    const submitting = transition(initialPopupState(), { type: 'capture' });
    const failed = transition(submitting, { type: 'unreachable' });
    expect(transition(failed, { type: 'capture' }).phase).toBe('submitting');
  });

  it('health pre-probe updates health only — it never blocks interaction (NFR3.6/预探不阻塞)', () => {
    const idle = initialPopupState();
    expect(transition(idle, { type: 'healthProbe', status: 'ok' })).toEqual({
      phase: 'idle',
      health: 'ok',
    });
    expect(transition(idle, { type: 'healthProbe', status: 'unauthorized' }).health).toBe(
      'unauthorized',
    );
    expect(transition(idle, { type: 'healthProbe', status: 'unreachable' }).health).toBe(
      'unreachable',
    );
    const submitting = transition(idle, { type: 'capture' });
    expect(transition(submitting, { type: 'healthProbe', status: 'ok' }).phase).toBe('submitting');
  });

  it('idle surfaces the probe state in its status text (三态预探, fd R-07)', () => {
    const ok = transition(initialPopupState(), { type: 'healthProbe', status: 'ok' });
    const bad = transition(initialPopupState(), { type: 'healthProbe', status: 'unauthorized' });
    const down = transition(initialPopupState(), { type: 'healthProbe', status: 'unreachable' });
    expect(statusTextKey(ok)).not.toContain('notRunning');
    expect(statusTextKey(bad)).toContain('unauthorized');
    expect(statusTextKey(down)).toContain('notRunning');
  });
});

describe('ariaLive mapping completeness (NFR6.4)', () => {
  it('every reachable state announces a non-empty key', () => {
    const idleStates: PopupState[] = [
      initialPopupState(),
      ...(['ok', 'unauthorized', 'unreachable'] as const).map((health) => ({
        phase: 'idle' as const,
        health,
      })),
    ];
    const submitting = transition(initialPopupState(), { type: 'capture' });
    const successCreated = transition(submitting, { type: 'result', outcome: 'created' });
    const successExisting = transition(submitting, { type: 'result', outcome: 'existing' });
    const failures = (['unauthorized', 'serverError', 'timeout'] as const).map((reason) =>
      transition(submitting, { type: 'error', reason }),
    );
    const allStates: PopupState[] = [
      ...idleStates,
      submitting,
      successCreated,
      successExisting,
      ...failures,
      transition(submitting, { type: 'unreachable' }),
      transition(submitting, { type: 'unpaired' }),
      transition(successCreated, { type: 'autoCloseElapsed' }),
    ];

    const keys = allStates.map((state) => ariaLiveTextKey(state));
    for (const key of keys) {
      expect(typeof key).toBe('string');
      expect(key.length).toBeGreaterThan(0);
      expect(key).toMatch(/^popup\.aria\./);
    }
    // The full mapping, pinned: idle(unknown) and idle(ok) intentionally share
    // one "ready" announcement — every other state has its own key.
    expect([...new Set(keys)].sort()).toEqual(
      [
        'popup.aria.closed',
        'popup.aria.failed.serverError',
        'popup.aria.failed.timeout',
        'popup.aria.failed.unauthorized',
        'popup.aria.failed.unpaired',
        'popup.aria.failed.unreachable',
        'popup.aria.health.notRunning',
        'popup.aria.health.unauthorized',
        'popup.aria.idle',
        'popup.aria.submitting',
        'popup.aria.success.created',
        'popup.aria.success.existing',
      ].sort(),
    );
  });
});
