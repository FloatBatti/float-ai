import type { EngineInterface } from 'claude-code'

import { chosenLanguage, isSpanish } from './language'

const EN = {
  command: 'Rewrite a rough prompt into a clearer one and put it in the prompt box: /refine <your draft>',
  typeDraft: 'Type your draft after the command: /refine <your draft>',
  inTheBox: 'Refined prompt put in the prompt box. Review it, then send.',
  copyIt: (text: string) => `Refined prompt (copy it into the box):\n\n${text}`,
  button: '✦ Refine prompt',
  working: 'Refining…',
  cancel: 'Cancel',
  done: 'Prompt refined.',
  undo: 'Undo',
  keep: 'Keep',
  dismiss: 'Dismiss',
  tooShort: 'Nothing to refine yet: write a longer draft, or type /refine followed by it.',
  changed: 'The draft changed while refining, so it was left as it is.',
  notTaken: 'The prompt box did not take the refined text.',
  cancelled: 'Cancelled.',
  failed: 'Could not refine the prompt.',
  failedWhy: (why: string) => `Could not refine the prompt (${why}).`,
  noResponse: 'Could not refine the prompt: the API sent no response. Try again.',
  apiError: (why: string, status: number) => `Could not refine the prompt: ${why} (API error ${status}).`,
  rateLimit: 'the usage limit is reached, try again when it resets',
  overloaded: 'the API is overloaded, try again in a moment',
  login: 'the login failed, run /login',
  empty: 'The model sent back an empty prompt.',
}

const ES: typeof EN = {
  command: 'Reescribe un pedido a medio armar en uno más claro y lo pone en el cuadro de texto: /refine <tu borrador>',
  typeDraft: 'Escribe tu borrador después del comando: /refine <tu borrador>',
  inTheBox: 'El pedido mejorado está en el cuadro de texto. Revísalo y envíalo.',
  copyIt: text => `Pedido mejorado (cópialo al cuadro de texto):\n\n${text}`,
  button: '✦ Mejorar pedido',
  working: 'Mejorando…',
  cancel: 'Cancelar',
  done: 'Pedido mejorado.',
  undo: 'Deshacer',
  keep: 'Dejarlo así',
  dismiss: 'Cerrar',
  tooShort: 'Todavía no hay nada que mejorar: escribe un borrador más largo, o /refine seguido del borrador.',
  changed: 'El borrador cambió mientras se mejoraba, así que quedó como está.',
  notTaken: 'El cuadro de texto no aceptó el pedido mejorado.',
  cancelled: 'Cancelado.',
  failed: 'No se pudo mejorar el pedido.',
  failedWhy: why => `No se pudo mejorar el pedido (${why}).`,
  noResponse: 'No se pudo mejorar el pedido: la API no respondió. Reintenta.',
  apiError: (why, status) => `No se pudo mejorar el pedido: ${why} (error ${status} de la API).`,
  rateLimit: 'llegaste al límite de uso, reintenta cuando se renueve',
  overloaded: 'la API está saturada, reintenta en un momento',
  login: 'falló el inicio de sesión, ejecuta /login',
  empty: 'El modelo devolvió un pedido vacío.',
}

/** What the mod says, in the person's language. */
export async function texts($: EngineInterface) {
  return isSpanish(await chosenLanguage($)) ? ES : EN
}
