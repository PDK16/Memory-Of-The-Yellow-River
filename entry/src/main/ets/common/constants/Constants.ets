export const ERAS: string[] = ['仰韶', '龙山', '夏商', '周', '汉唐', '宋'];

export function eraColor(era: string): string {
  if (era === '仰韶') {
    return '#E53E3E';
  }
  if (era === '龙山') {
    return '#DD6B20';
  }
  if (era === '夏商') {
    return '#D69E2E';
  }
  if (era === '周') {
    return '#38A169';
  }
  if (era === '汉唐') {
    return '#3182CE';
  }
  if (era === '宋') {
    return '#805AD5';
  }
  return '#8B5CF6';
}

export const COLOR_PRIMARY: string = '#111827';
export const COLOR_TEXT_PRIMARY: string = '#111827';
export const COLOR_TEXT_SECONDARY: string = '#6B7280';
export const COLOR_TEXT_TERTIARY: string = '#9CA3AF';
export const COLOR_CARD_BG: string = '#F9FAFB';
export const COLOR_SELECTED: string = '#E8EEF9';
export const COLOR_UNSELECTED: string = '#F2F4F7';
export const COLOR_FAVORITE: string = '#F59E0B';
export const COLOR_DANGER: string = '#DC2626';
export const COLOR_DEMO: string = '#D97706';
export const COLOR_PAGE_BG: string = '#FFFFFF';
// 业务服务器基地址（cpolar 内网穿透公网地址，隧道名 yellowriver；
// 免费版隧道地址在 cpolar 重启/到期后会变化，届时需同步更新此处）
// 当前使用 cpolar 公网地址：真机（蜂窝/WiFi）与模拟器均可直接访问；
// 若仅在模拟器调试，也可改为 'http://10.0.2.2:8000'（模拟器 NAT 网关指向宿主机）
export const SERVER_BASE: string = 'http://1c747455.r5.cpolar.top';

