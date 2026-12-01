import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Painel } from '../types'
import { configuracoes, motores } from './painel'

const COR_PROPRIEDADE = '#ffffff'
const COR_VALOR = '#d2d2d2'

const painel = atom({ plugin: 'operador-painel', key: 'painel' } as const, null)

async function tentar<T>(chamada: () => Promise<T>, padrao: T): Promise<T> {
  try {
    return await chamada()
  } catch {
    return padrao
  }
}

async function lerTexto($: EngineInterface, caminho: string): Promise<string | undefined> {
  const texto = await tentar(() => $.fs.read(caminho), undefined)
  return typeof texto === 'string' ? texto : undefined
}

async function modulos($: EngineInterface, raiz: string): Promise<string[]> {
  const nomes = new Set<string>()
  for (const pasta of [`${raiz}/.claude/core`, `${raiz}/operacao/docs/core`]) {
    for (const item of await tentar(() => $.fs.list(pasta), [])) {
      const nome = item.name.replace(/\.md$/, '')
      if (item.kind === 'file' && item.name.endsWith('.md') && /^[a-z0-9-]+$/.test(nome)) nomes.add(nome)
    }
  }
  return [...nomes].sort()
}

async function atualizar($: EngineInterface, raizDaSessao: string): Promise<void> {
  const raizes = new Set([raizDaSessao, await tentar(() => $.session.cwd(), '')])
  for (const raiz of raizes) {
    const operacao = raiz === '' ? undefined : await lerTexto($, `${raiz}/operacao/docs/operacao.md`)
    if (operacao === undefined) continue
    const uso = await tentar(() => $.session.usage(), undefined)
    const novo: Painel = {
      configuracoes: configuracoes(operacao, await modulos($, raiz)),
      ...motores(operacao, (await lerTexto($, `${raiz}/operacao/docs/ferramentas.md`)) ?? ''),
      turnos: await tentar(() => $.session.turns(), 0),
      contexto: uso?.context.percent ?? null,
    }
    await update($, painel, () => novo)
    return
  }
  await update($, painel, () => null)
}

export const register: Register = on => {
  let raizDaSessao = ''

  on('session.start', async ($, e, next) => {
    raizDaSessao = e.cwd
    const iniciada = await next(e)
    await atualizar($, raizDaSessao)
    return iniciada
  }).catch(($, e, next) => next(e))

  on('turn.complete', async ($, e, next) => {
    if (e.agentId === undefined) await atualizar($, raizDaSessao)
    return next(e)
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const p = await read($, painel)
    if (p === null || e.props.hasSurvey) return next(e)

    const { Box, Text } = $.ui.resolve(e)
    const alerta = p.contexto === null ? null : p.contexto >= 75 ? 'red' : p.contexto >= 50 ? 'yellow' : null
    const contexto = p.contexto === null ? '–' : `${p.contexto}%`
    const processamento = p.subagentes || 'to be set in /operador-iniciar'
    const modelos = p.modelos
      ? [p.modelos, ...p.grupos.map(g => `[${g.modelo} | ${g.esforcos.join(', ')}]`)].join(' ')
      : 'to be set in /operador-iniciar'

    return (
      <Box flexDirection="column" width={e.props.bodyColumns}>
        <Box flexDirection="row" justifyContent="space-between">
          <Box flexDirection="row">
            <Text color={COR_PROPRIEDADE}>Settings: </Text>
            {p.configuracoes.map((c, i) => (
              <Box flexDirection="row">
                {i > 0 ? <Text dimColor> | </Text> : null}
                <Text color={c.ligado ? 'green' : 'gray'}>■</Text>
                <Text color={COR_VALOR}>{` ${c.nome}${c.detalhe ? ` (${c.detalhe})` : ''}`}</Text>
              </Box>
            ))}
          </Box>
          <Text>
            <Text color={alerta ?? COR_PROPRIEDADE}>turn </Text>
            <Text color={alerta ?? COR_VALOR}>{`${p.turnos}`}</Text>
            <Text dimColor> | </Text>
            <Text color={alerta ?? COR_PROPRIEDADE}>context </Text>
            <Text color={alerta ?? COR_VALOR}>{contexto}</Text>
          </Text>
        </Box>
        {e.props.isCollapsed ? null : (
          <Box flexDirection="column">
            <Text>
              <Text color={COR_PROPRIEDADE}>Processing: </Text>
              <Text color={COR_VALOR}>{processamento}</Text>
            </Text>
            <Text>
              <Text color={COR_PROPRIEDADE}>Models: </Text>
              <Text color={COR_VALOR}>{modelos}</Text>
            </Text>
          </Box>
        )}
      </Box>
    )
  }).catch(($, e, next) => next(e))
}
