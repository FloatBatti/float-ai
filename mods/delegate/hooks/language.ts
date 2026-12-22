import type { EngineInterface } from 'claude-code'

// The same file in each of float-ai's mods: a plugin cannot import from another one's folder.
// A language that cannot be read never stops the mod: it speaks English.

/** The language the person chose: Claude Code's `language` setting, else the one of float-ai's menus. */
export async function chosenLanguage($: EngineInterface): Promise<string> {
  const setting = await $.settings.read({ key: 'language' }).catch(() => undefined)
  if (typeof setting === 'string' && setting.trim() !== '') return setting.trim()
  // float-ai's install writes it in settings.json.
  const menus = ((await $.env.get('FLOAT_MODS_LANG').catch(() => undefined)) ?? '').trim()
  return menus === 'es' ? 'Spanish' : menus === 'en' ? 'English' : menus
}

/** Whether that language, by name or by code, is Spanish. The mods speak Spanish or English. */
export const isSpanish = (language: string) => /^es([-_].*)?$|spanish|español|espanol|castellano/i.test(language)
