// 从万象轻页插件包（.qyplugin，ZIP）或它的 manifest.json 读出底栏页签（contributes.homeTabs），
// 给“导航图标 › 插件页签”生成键，预览里没给主题图标的插件页签用插件自带的图标。
// 插件包只在本机读，图标不进主题包。
import { unzipSync } from 'fflate';
import { isNavigationPluginKey } from '../../../../entry/src/main/ets/theme/share/ThemePackageFormat.ts';

export interface PluginTabIcon {
  bytes: Uint8Array;
  /** svg、png、webp、jpg 等，按文件名后缀。 */
  ext: string;
}

export interface PluginTabInfo {
  pluginId: string;
  pluginName: string;
  tabId: string;
  title: string;
  /** 页签图标，没有时用插件图标，再没有为 null。 */
  icon: PluginTabIcon | null;
}

export interface PluginTabsResult {
  pluginId: string;
  pluginName: string;
  tabs: PluginTabInfo[];
  /** 只进轻应用、不进底栏的页签（slot: toolsOnly）个数，用于提示。 */
  toolsOnly: number;
}

const MAX_PLUGIN_BYTES = 80 * 1024 * 1024;
const MAX_ICON_BYTES = 2 * 1024 * 1024;
const ICON_EXTS = ['svg', 'png', 'webp', 'jpg', 'jpeg', 'gif', 'bmp'];

const isZip = (bytes: Uint8Array): boolean => bytes.length > 4 && bytes[0] === 0x50 && bytes[1] === 0x4B;
const text = (value: unknown): string => (typeof value === 'string' ? value.trim() : '');

/** 插件内相对路径：去掉 ./ 和开头的 /，拒绝 ..。 */
function relPath(value: string): string {
  const path = value.replace(/\\/g, '/').replace(/^\.\//, '').replace(/^\/+/, '');
  if (!path || path.split('/').includes('..')) return '';
  return path;
}

function parseManifest(bytes: Uint8Array): any {
  let manifest: any;
  try {
    manifest = JSON.parse(new TextDecoder().decode(bytes).replace(/^﻿/, ''));
  } catch (_) {
    throw new Error('插件的 manifest.json 不是有效的 JSON');
  }
  if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)) throw new Error('插件的 manifest.json 顶层必须是对象');
  const id = text(manifest.id);
  if (!isNavigationPluginKey(id) || id.includes(':')) throw new Error(`插件 ID「${id}」格式不对`);
  return manifest;
}

/**
 * 读插件包或 manifest.json 的字节。ZIP 里 manifest.json 可以在根目录或唯一的顶层文件夹里。
 * 只认进底栏的页签（slot 不是 toolsOnly）。
 */
export function readPluginTabs(bytes: Uint8Array): PluginTabsResult {
  if (bytes.length > MAX_PLUGIN_BYTES) throw new Error('插件包超过 80 MB');
  let manifestBytes: Uint8Array;
  let root = '';
  let zip: Uint8Array | null = null;
  if (isZip(bytes)) {
    zip = bytes;
    let manifestName = '';
    const found = unzipSync(bytes, {
      filter: (file) => {
        const name = file.name.replace(/\\/g, '/');
        if (!/(^|\/)manifest\.json$/.test(name) || name.split('/').length > 2) return false;
        if (manifestName && manifestName.length <= name.length) return false;
        manifestName = name;
        return true;
      }
    });
    if (!manifestName || !found[manifestName]) throw new Error('插件包里没有 manifest.json');
    manifestBytes = found[manifestName];
    root = manifestName.substring(0, manifestName.length - 'manifest.json'.length);
  } else {
    manifestBytes = bytes;
  }
  const manifest = parseManifest(manifestBytes);
  const pluginId = text(manifest.id);
  const pluginName = text(manifest.name) || pluginId;
  const contributes = manifest.contributes && typeof manifest.contributes === 'object' ? manifest.contributes : {};
  const homeTabs: any[] = Array.isArray(contributes.homeTabs) ? contributes.homeTabs : [];
  const tabs: PluginTabInfo[] = [];
  let toolsOnly = 0;
  const iconPaths = new Set<string>();
  const pluginIcon = relPath(text(manifest.icon));
  if (pluginIcon) iconPaths.add(pluginIcon);
  const pending: { tabId: string; title: string; icon: string }[] = [];
  for (const tab of homeTabs) {
    if (!tab || typeof tab !== 'object') continue;
    const tabId = text(tab.id);
    if (!tabId || !isNavigationPluginKey(`${pluginId}:${tabId}`)) continue;
    if (text(tab.slot) === 'toolsOnly') { toolsOnly++; continue; }
    const icon = relPath(text(tab.icon));
    if (icon) iconPaths.add(icon);
    pending.push({ tabId, title: text(tab.title) || tabId, icon });
  }
  const icons = new Map<string, PluginTabIcon>();
  if (zip && iconPaths.size) {
    const wanted = new Map([...iconPaths].map((path) => [root + path, path]));
    const raw = unzipSync(zip, { filter: (file) => wanted.has(file.name.replace(/\\/g, '/')) && file.originalSize <= MAX_ICON_BYTES });
    for (const [name, data] of Object.entries(raw)) {
      const path = wanted.get(name.replace(/\\/g, '/'));
      const ext = path ? path.substring(path.lastIndexOf('.') + 1).toLowerCase() : '';
      if (path && ICON_EXTS.includes(ext)) icons.set(path, { bytes: data, ext: ext === 'jpeg' ? 'jpg' : ext });
    }
  }
  for (const tab of pending) {
    tabs.push({ pluginId, pluginName, tabId: tab.tabId, title: tab.title,
      icon: icons.get(tab.icon) || icons.get(pluginIcon) || null });
  }
  return { pluginId, pluginName, tabs, toolsOnly };
}
