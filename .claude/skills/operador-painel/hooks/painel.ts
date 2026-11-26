import type { Configuracao } from '../types'

const SIM = /^sim\b/i

function valorDaLinha(linhas: readonly string[], chave: RegExp): string {
  const linha = linhas.find(l => chave.test(l))
  return linha === undefined ? '' : linha.slice(linha.indexOf(':') + 1).trim()
}

export function configuracoes(operacao: string, modulos: readonly string[]): Configuracao[] {
  const linhas = operacao.split(/\r?\n/)
  const lista: Configuracao[] = modulos.map(nome => ({
    nome,
    ligado: SIM.test(valorDaLinha(linhas, new RegExp(`^\\s*-\\s*${nome}\\s*:`, 'i'))),
  }))
  const paralelo = valorDaLinha(linhas, /cart(õ|o)es em paralelo\s*:/i)
  const limite = paralelo.match(/^\d+/)?.[0]
  if (limite !== undefined && Number(limite) > 1) lista.push({ nome: 'paralelo', ligado: true, detalhe: limite })
  else lista.push({ nome: 'paralelo', ligado: limite === undefined && SIM.test(paralelo) })
  return lista
}

export function motores(ferramentas: string): { subagentes: string; modelos: string } {
  const secao = ferramentas.split(/^##\s+/m).find(s => /^motores\b/i.test(s)) ?? ''
  const campo = (nome: string) => (secao.match(new RegExp(`^${nome}\\s*:\\s*(.+)$`, 'im'))?.[1] ?? '').trim().toLowerCase()
  const sub = campo('subagentes')
  const mod = campo('modelos')
  return {
    subagentes: sub.startsWith('secund') ? 'conta secundária (CLI)'
      : sub.startsWith('pergunt') ? 'perguntar a cada subagente'
      : sub.startsWith('principal') ? 'só a conta principal'
      : '',
    modelos: mod.startsWith('setup') ? 'setup seu' : mod.startsWith('padr') ? 'padrão do operador' : '',
  }
}
