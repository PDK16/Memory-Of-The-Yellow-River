export class DevSyncMock {
  private static enabled: boolean = false;
  private static pending: number = 0;
  private static listeners: Array<() => void> = [];

  static enable(): void {
    DevSyncMock.enabled = true;
  }

  static isEnabled(): boolean {
    return DevSyncMock.enabled;
  }

  static simulateChange(): void {
    if (!DevSyncMock.enabled) {
      return;
    }
    DevSyncMock.pending++;
    DevSyncMock.fire();
  }

  static simulateSyncDone(): void {
    DevSyncMock.pending = 0;
    DevSyncMock.fire();
  }

  static pendingCount(): number {
    return DevSyncMock.pending;
  }

  static onDataChange(cb: () => void): void {
    DevSyncMock.listeners.push(cb);
  }

  static clear(): void {
    DevSyncMock.enabled = false;
    DevSyncMock.pending = 0;
    DevSyncMock.listeners = [];
  }

  private static fire(): void {
    for (let i = 0; i < DevSyncMock.listeners.length; i++) {
      DevSyncMock.listeners[i]();
    }
  }
}
