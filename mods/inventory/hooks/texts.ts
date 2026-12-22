import type { EngineInterface } from 'claude-code'

import { chosenLanguage, isSpanish } from './language'

const EN = {
  command: 'Browse your mods, plugins and skills, and ask Haiku to explain one',
  title: 'Inventory',
  opened: 'Inventory opened.',
  back: 'Back',
  check: 'Check for updates',
  update: 'Update',
  explain: 'Explain with Haiku',
  explainAgain: 'Explain again',
  noAnswer: 'Haiku could not answer. Try again in a moment.',
  noDescription: '_No description._',
  checking: 'Checking for a newer commit…',
  current: 'Up to date.',
  updating: 'Updating…',
  available: (from: string, to: string) => `Update available: ${from} → ${to}`,
  reading: 'Haiku is reading it…',
  refresh: 'Refresh',
  working: 'Working…',
  scanning: 'Reading your setup…',
  nothing: 'Nothing here.',
  prev: 'Prev',
  next: 'Next',
  hint: 'Pick a row to see it · Esc returns to the prompt',
  badgeUpdate: 'update',
  badgeUpdating: 'updating',
  notReached: (repo: string) => `Could not reach ${repo}`,
  unknown: 'unknown error',
  updateFailed: (why: string) => `float.ps1 skills failed: ${why}`,
  allUpdated: 'Skills updated. Restart Claude Code so it loads them.',
  noneUpdated: 'No skill was updated: open one to see why.',
  someUpdated: (done: number, all: number) =>
    `${done} of ${all} skills updated: open the others to see why. Restart Claude Code so it loads the new ones.`,
}

const ES: typeof EN = {
  command: 'Recorre tus mods, plugins y skills, y pídele a Haiku que te explique uno',
  title: 'Inventario',
  opened: 'Se abrió el inventario.',
  back: 'Volver',
  check: 'Buscar actualizaciones',
  update: 'Actualizar',
  explain: 'Explicar con Haiku',
  explainAgain: 'Explicar de nuevo',
  noAnswer: 'Haiku no pudo responder. Reintenta en un momento.',
  noDescription: '_Sin descripción._',
  checking: 'Buscando un commit más nuevo…',
  current: 'Al día.',
  updating: 'Actualizando…',
  available: (from, to) => `Actualización disponible: ${from} → ${to}`,
  reading: 'Haiku lo está leyendo…',
  refresh: 'Recargar',
  working: 'Trabajando…',
  scanning: 'Leyendo lo que tienes instalado…',
  nothing: 'No hay nada aquí.',
  prev: 'Anterior',
  next: 'Siguiente',
  hint: 'Elige una fila para verla · Esc vuelve al cuadro de texto',
  badgeUpdate: 'actualizar',
  badgeUpdating: 'actualizando',
  notReached: repo => `No se pudo llegar a ${repo}`,
  unknown: 'error desconocido',
  updateFailed: why => `Falló float.ps1 skills: ${why}`,
  allUpdated: 'Skills actualizadas. Reinicia Claude Code para que las cargue.',
  noneUpdated: 'No se actualizó ninguna skill: abre una para ver por qué.',
  someUpdated: (done, all) =>
    `Se actualizaron ${done} de ${all} skills: abre las otras para ver por qué. Reinicia Claude Code para que cargue las nuevas.`,
}

/** What the mod says, in the person's language. */
export async function texts($: EngineInterface) {
  return isSpanish(await chosenLanguage($)) ? ES : EN
}
