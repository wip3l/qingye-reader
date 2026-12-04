/** 背景声的六种自然声。声音本身由 AmbientSynth 合成，这里只管取值与名字。 */
export class AmbientSoundStyles {
  static readonly KINDS: string[] = ['rain', 'sea', 'fire', 'wind', 'brook', 'night'];

  static label(kind: string): string {
    if (kind === 'sea') return '海浪';
    if (kind === 'fire') return '篝火';
    if (kind === 'wind') return '林风';
    if (kind === 'brook') return '溪流';
    if (kind === 'night') return '夏夜';
    return '雨声';
  }

  static normalize(value: string): string {
    return AmbientSoundStyles.KINDS.includes(value) ? value : 'rain';
  }

  static next(kind: string): string {
    const index = AmbientSoundStyles.KINDS.indexOf(AmbientSoundStyles.normalize(kind));
    return AmbientSoundStyles.KINDS[(index + 1) % AmbientSoundStyles.KINDS.length];
  }
}
