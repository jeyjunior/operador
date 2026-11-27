import { expect, test } from 'claude-code/testing'

import { configuracoes, motores } from './painel'

const OPERACAO = '# Operação\r\n\r\n## Configurações\r\n- Cartões em paralelo: não\r\n- clear: sim\r\n- truth: não\r\n'
const FERRAMENTAS = '# Ferramentas\n\n## Motores\n\nSalvo em: 2026-11-26\nSubagentes: cli conta1\nModelos: padrão\n'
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
  expect(configuracoes(OPERACAO, ['clear', 'truth'])).toEqual([
    { nome: 'clear', ligado: true },
    { nome: 'truth', ligado: false },
    { nome: 'parallel', ligado: false },
  ])
  expect(configuracoes('- Cartões em paralelo: 3', [])).toEqual([{ nome: 'parallel', ligado: true, detalhe: '3' }])
  expect(configuracoes('- Cartões em paralelo: sim', [])).toEqual([{ nome: 'parallel', ligado: true }])
  expect(configuracoes('- Cartões em paralelo: 1', [])).toEqual([{ nome: 'parallel', ligado: false }])
  expect(motores(OPERACAO, FERRAMENTAS)).toEqual({
    subagentes: 'CLI (conta1)',
    modelos: 'default',
    grupos: [
      { modelo: 'sonnet', esforcos: ['low', 'medium'] },
      { modelo: 'opus', esforcos: ['high'] },
    ],
  })
  const SETUP = [
    '## Configurações',
    '- Subagentes: app (usuário, 2026-11-26)',
    '- Modelos: setup',
    '',
    '| Tipo | Modelo | Esforço |',
    '|---|---|---|',
    '| Pesquisa | sonnet | medium |',
    '| Análise | Opus | high |',
    '| Execução | sonnet | baixo |',
    '| Criação | sonnet | medium |',
    '| Conferência | haiku | low |',
    '',
    '## MCP por lugar',
    '| Trello | cli conta1 | mcp__x__ | mcp__x__read* |',
  ].join('\n')
  expect(motores(SETUP, FERRAMENTAS)).toEqual({
    subagentes: 'App',
    modelos: 'custom',
    grupos: [
      { modelo: 'sonnet', esforcos: ['low', 'medium'] },
      { modelo: 'opus', esforcos: ['high'] },
      { modelo: 'haiku', esforcos: ['low'] },
    ],
  })
  const config = (linha: string) => ['## Configurações', linha, '', '## Outra', '- Subagentes: app'].join('\n')
  expect(motores(config('- Subagentes: cli claude'), FERRAMENTAS).subagentes).toBe('CLI (claude)')
  expect(motores(config('- Subagentes: cli'), '').subagentes).toBe('CLI (auto)')
  expect(motores(config('- Subagentes: perguntar'), '').subagentes).toBe('ask each time')
  expect(motores(config('- clear: sim'), '').subagentes).toBe('App')
  expect(motores('', '')).toEqual({ subagentes: 'App', modelos: 'default', grupos: [
    { modelo: 'sonnet', esforcos: ['low', 'medium'] },
    { modelo: 'opus', esforcos: ['high'] },
  ] })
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
          value: ['clear.md', 'truth.md'].map(name => ({ name, kind: 'file' as const, size: 1, mtimeMs: 0, isLink: false })),
        }
      : next(e),
  )
  on('session.turns', () => ({ value: 29 }))
  on('session.usage', () => ({ value: { startedAt: 0, context: { window: 200000, tokens: 94000, percent: 47 }, rateLimits: [] } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))

  await $.session.start({ cwd: '/op', surface: 'desktop', isInteractive: true })

  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...BARRA, surface })
    expect((await ui.find({ type: 'Text', text: /Settings/ }))?.text).toBe('Settings: ')
    expect(await ui.findAll({ type: 'Text', text: /^■$/ })).toHaveLength(3)
    expect((await ui.find({ type: 'Text', text: /clear/ }))?.text).toBe(' clear')
    expect((await ui.find({ type: 'Text', text: /truth/ }))?.text).toBe(' truth')
    expect((await ui.find({ type: 'Text', text: /parallel/ }))?.text).toBe(' parallel')
    expect((await ui.find({ type: 'Text', text: /turn/ }))?.text).toBe('turn 29 | context 47%')
    expect((await ui.find({ type: 'Text', text: /Processing/ }))?.text).toBe('Processing: CLI (conta1)')
    expect((await ui.find({ type: 'Text', text: /Models/ }))?.text).toBe('Models: default [sonnet | low, medium] [opus | high]')
    await ui.unmount()
  }
})

test('fora de uma operação, a barra não aparece', async ($, on) => {
  on('session.cwd', () => ({ value: '/outra' }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))

  await $.session.start({ cwd: '/outra', surface: 'desktop', isInteractive: true })

  const ui = await $.ui.mount({ ...BARRA, surface: 'desktop' })
  expect((await ui.find({ type: 'Text', text: /Settings/ }))?.text).toBeUndefined()
  await ui.unmount()
})
