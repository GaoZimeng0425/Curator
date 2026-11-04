// Popup state machine (EC-1, NFR2.4/6.4): pure functions, zero IO — the popup
// renders from these states without awaiting anything (300ms budget path).

import type { CaptureOutcome } from './captureClient';

export type SuccessOutcome = CaptureOutcome;

/** The five failure causes from the fd error matrix (W2.4). */
export type FailureReason = 'unpaired' | 'unreachable' | 'unauthorized' | 'serverError' | 'timeout';

/** Pre-probe result (fd W1.5): 401 = pairing invalid, transport = not running. */
export type HealthProbe = 'unknown' | 'ok' | 'unauthorized' | 'unreachable';

export interface PopupState {
  phase: 'idle' | 'submitting' | 'success' | 'failed' | 'closed';
  outcome?: SuccessOutcome;
  failureReason?: FailureReason;
  health: HealthProbe;
}

export type PopupEvent =
  | { type: 'capture' }
  | { type: 'result'; outcome: SuccessOutcome }
  | { type: 'error'; reason: Exclude<FailureReason, 'unpaired' | 'unreachable'> }
  | { type: 'unreachable' }
  | { type: 'unpaired' }
  | { type: 'healthProbe'; status: Exclude<HealthProbe, 'unknown'> }
  | { type: 'autoCloseElapsed' };

/** The ✓ stays on screen about 1s before the popup closes itself (fd R-08). */
export const SUCCESS_AUTOCLOSE_MS = 1000;

export function initialPopupState(): PopupState {
  return { phase: 'idle', health: 'unknown' };
}

/**
 * Transition rules: `health` is orthogonal to the capture phases — the probe
 * only updates the status line and never blocks the Capture button (the probe
 * result lands whenever it lands). `success` absorbs everything except the
 * auto-close timer; `closed` absorbs everything (the window is gone).
 */
export function transition(state: PopupState, event: PopupEvent): PopupState {
  if (state.phase === 'closed') {
    return state;
  }
  switch (event.type) {
    case 'healthProbe':
      return { ...state, health: event.status };
    case 'autoCloseElapsed':
      return state.phase === 'success' ? { ...state, phase: 'closed' } : state;
    case 'capture':
      // Retry from `failed` stays armed (manual re-click, W4 matrix);
      // re-capture during `success` is ignored — the auto-close owns that window.
      return state.phase === 'success' ? state : { ...state, phase: 'submitting' };
    case 'result':
      return { ...state, phase: 'success', outcome: event.outcome };
    case 'error':
      return { ...state, phase: 'failed', failureReason: event.reason };
    case 'unreachable':
      return { ...state, phase: 'failed', failureReason: 'unreachable' };
    case 'unpaired':
      return { ...state, phase: 'failed', failureReason: 'unpaired' };
  }
}

/**
 * Visible status text key. In idle the pre-probe state decides the message:
 * unreachable means Curator is not running — shown immediately, without
 * waiting for a submit timeout (fd W1.5).
 */
export function statusTextKey(state: PopupState): string {
  switch (state.phase) {
    case 'submitting':
      return 'popup.status.submitting';
    case 'success':
      return `popup.status.success.${state.outcome ?? 'created'}`;
    case 'failed':
      return `popup.status.failed.${state.failureReason ?? 'serverError'}`;
    case 'closed':
      return 'popup.status.closed';
    case 'idle':
      if (state.health === 'unauthorized') {
        return 'popup.health.unauthorized';
      }
      if (state.health === 'unreachable') {
        return 'popup.health.notRunning';
      }
      return 'popup.status.idle';
  }
}

/**
 * aria-live announcement key (NFR6.4): every reachable state must announce
 * something — screen readers hear the same five-cause matrix sighted users see.
 */
export function ariaLiveTextKey(state: PopupState): string {
  if (state.phase === 'idle') {
    if (state.health === 'unauthorized') {
      return 'popup.aria.health.unauthorized';
    }
    if (state.health === 'unreachable') {
      return 'popup.aria.health.notRunning';
    }
    return 'popup.aria.idle';
  }
  if (state.phase === 'success') {
    return `popup.aria.success.${state.outcome ?? 'created'}`;
  }
  if (state.phase === 'failed') {
    return `popup.aria.failed.${state.failureReason ?? 'serverError'}`;
  }
  return `popup.aria.${state.phase}`;
}
