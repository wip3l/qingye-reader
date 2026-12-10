// 目标应用：主题包给开源轻页用、给万象轻页用，还是两者通用。只是编辑器的偏好（存在本机），不写进主题包，包格式两个应用一样。
// 它决定基底主题和气泡样式列哪些、导航图标里轻应用与插件页签收不收起、预览底栏能选哪些页签，以及检查提示什么。
export type AppId = 'oss' | 'wanxiang';
export type TargetApp = 'both' | AppId;

export const APP_LABEL: Record<AppId, string> = { oss: '开源轻页', wanxiang: '万象轻页' };
export const TARGET_CHOICES: [TargetApp, string][] = [['both', '两者通用'], ['wanxiang', '万象轻页'], ['oss', '开源轻页']];
const STORAGE_KEY = 'qy-theme-editor.target';

function stored(): TargetApp {
  try {
    const value = localStorage.getItem(STORAGE_KEY);
    if (value === 'oss' || value === 'wanxiang' || value === 'both') return value;
  } catch (_) {
    // 没有本地存储时用默认值。
  }
  return 'both';
}

let current: TargetApp = stored();

export function targetApp(): TargetApp {
  return current;
}

export function setTargetApp(value: TargetApp): void {
  current = value;
  try { localStorage.setItem(STORAGE_KEY, value); } catch (_) { /* 无存储 */ }
}

/** 目标应用里要照顾到的应用。 */
export function targetApps(): AppId[] {
  return current === 'both' ? ['oss', 'wanxiang'] : [current];
}

export function targetIncludes(app: AppId): boolean {
  return current === 'both' || current === app;
}

/** apps 覆盖了全部目标应用。 */
export function availableInTarget(apps: string[] | undefined): boolean {
  return !apps || targetApps().every((app) => apps.includes(app));
}

/** 目标应用里缺这个东西的那些应用，如“万象轻页”；都有时为空串。 */
export function missingApps(apps: string[] | undefined): string {
  if (!apps) return '';
  return targetApps().filter((app) => !apps.includes(app)).map((app) => APP_LABEL[app]).join('、');
}

/** “只在开源轻页里有”这样的说明；两个应用都有时为空串。 */
export function appsNote(apps: string[] | undefined): string {
  if (!apps || apps.length !== 1) return '';
  return `仅${APP_LABEL[apps[0] as AppId] || apps[0]}`;
}
