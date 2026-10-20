function pad(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString();
}

export function formatTime(ts: number): string {
  const d: Date = new Date(ts);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

/** 相对时间格式化：刚刚 / N分钟前 / N小时前 / N天前，超过30天回退为完整时间（信息流卡片展示用） */
export function formatRelativeTime(ts: number): string {
  const diff: number = Date.now() - ts;
  if (diff < 60000) {
    return '刚刚';
  }
  if (diff < 3600000) {
    return `${Math.floor(diff / 60000)}分钟前`;
  }
  if (diff < 86400000) {
    return `${Math.floor(diff / 3600000)}小时前`;
  }
  if (diff < 2592000000) {
    return `${Math.floor(diff / 86400000)}天前`;
  }
  return formatTime(ts);
}
