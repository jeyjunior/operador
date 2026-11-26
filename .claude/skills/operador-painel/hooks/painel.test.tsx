import { expect, test } from 'claude-code/testing'

import { configuracoes, motores } from './painel'

const OPERACAO = '# Operação\r\n\r\n## Configurações\r\n- Cartões em paralelo: não\r\n- eli5: sim\r\n- verdade: não\r\n'
const FERRAMENTAS = '# Ferramentas\n\n## Motores\n\nSalvo em: 2026-11-26\nSubagentes: secundária no ciclo\nModelos: padrão\n'
const ARQUIVOS: Record<string, string> = {
  '/op/operacao/docs/operacao.md': OPERACAO,
  '/op/operacao/docs/ferramentas.md': FERRAMENTAS,
}
const semDrive = (caminho: string) => caminho.split('\\').join('/').replace(/^[A-Za-z]:/, '')
const BARRA = {
  plugin: 'operador-painel',
  component: 'AbovePrompt',
  props: {
    hasSurvey: false,
    isCollapsed: false,
    isWorking: false,
    maxRows: 4,
    bodyColumns: 120,
    scroll: { offset: 0, bodyRows: 4 },
    view: {},
  },
} as const

test('lê os módulos, o paralelo e os motores', async () => {
  expect(configuracoes(OPERACAO, ['eli5', 'verdade'])).toEqual([
    { nome: 'eli5', ligado: true },
    { nome: 'verdade', ligado: false },
    { nome: 'paralelo', ligado: false },
  ])
  expect(configuracoes('- Cartões em paralelo: 3', [])).toEqual([{ nome: 'paralelo', ligado: true, detalhe: '3' }])
  expect(configuracoes('- Cartões em paralelo: sim', [])).toEqual([{ nome: 'paralelo', ligado: true }])
  expect(configuracoes('- Cartões em paralelo: 1', [])).toEqual([{ nome: 'paralelo', ligado: false }])
  expect(motores(FERRAMENTAS)).toEqual({ subagentes: 'conta secundária (CLI)', modelos: 'padrão do operador' })
  expect(motores('')).toEqual({ subagentes: '', modelos: '' })
})

test('a barra mostra configurações, turno e contexto, no terminal e no app', async ($, on) => {
  on('session.cwd', () => ({ value: '/op' }))
  on('fs.read', (_, e, next) => {
    const texto = ARQUIVOS[semDrive(e.path)]
    return texto === undefined ? next(e) : { value: texto }
  })
  on('fs.list', (_, e, next) =>
    semDrive(e.path) === '/op/.claude/core'
      ? {
          value: ['eli5.md', 'verdade.md'].map(name => ({ name, kind: 'file' as const, size: 1, mtimeMs: 0, isLink: false })),
        }
      : next(e),
  )
  on('session.turns', () => ({ value: 29 }))
  on('session.usage', () => ({ value: { startedAt: 0, context: { window: 200000, tokens: 94000, percent: 47 }, rateLimits: [] } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))

  await $.session.start({ cwd: '/op', surface: 'desktop', isInteractive: true })

  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...BARRA, surface })
    expect((await ui.find({ type: 'Text', text: /\[on\] eli5/ }))?.text).toBe('[on] eli5')
    expect((await ui.find({ type: 'Text', text: /verdade/ }))?.text).toBe(' · [off] verdade')
    expect((await ui.find({ type: 'Text', text: /paralelo/ }))?.text).toBe(' · [off] paralelo')
    expect((await ui.find({ type: 'Text', text: /turno/ }))?.text).toBe('turno 29 · contexto 47%')
    expect((await ui.find({ type: 'Text', text: /processar dados/ }))?.text).toBe(
      'processar dados: conta secundária (CLI) · modelos: padrão do operador',
    )
    await ui.unmount()
  }
})

test('fora de uma operação, a barra não aparece', async ($, on) => {
  on('session.cwd', () => ({ value: '/outra' }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))

  await $.session.start({ cwd: '/outra', surface: 'desktop', isInteractive: true })

  const ui = await $.ui.mount({ ...BARRA, surface: 'desktop' })
  expect((await ui.find({ type: 'Text', text: /configurações/ }))?.text).toBeUndefined()
  await ui.unmount()
})
