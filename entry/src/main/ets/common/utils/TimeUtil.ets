function pad(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString();
}

export function formatTime(ts: number): string {
  const d: Date = new Date(ts);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
