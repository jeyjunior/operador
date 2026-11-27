import type { Configuracao, GrupoDeModelo } from '../types'

const SIM = /^sim\b/i
const ORDEM_DOS_ESFORCOS = ['low', 'medium', 'high', 'xhigh', 'max']
const ESFORCO_EM_INGLES: Record<string, string> = { baixo: 'low', 'médio': 'medium', medio: 'medium', alto: 'high' }
const PADRAO_DO_KIT: GrupoDeModelo[] = [
  { modelo: 'sonnet', esforcos: ['low', 'medium'] },
  { modelo: 'opus', esforcos: ['high'] },
]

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
  if (limite !== undefined && Number(limite) > 1) lista.push({ nome: 'parallel', ligado: true, detalhe: limite })
  else lista.push({ nome: 'parallel', ligado: limite === undefined && SIM.test(paralelo) })
  return lista
}

export function gruposDoSetup(secao: string): GrupoDeModelo[] {
  const grupos: GrupoDeModelo[] = []
  for (const linha of secao.split(/\r?\n/)) {
    const celulas = linha.split('|').slice(1, -1).map(c => c.trim().toLowerCase())
    if (celulas.length < 3 || celulas[0] === 'tipo' || /^-+$/.test(celulas[0] ?? '')) continue
    const modelo = celulas[1] ?? ''
    const esforco = ESFORCO_EM_INGLES[celulas[2] ?? ''] ?? celulas[2] ?? ''
    if (modelo === '' || esforco === '') continue
    let grupo = grupos.find(g => g.modelo === modelo)
    if (grupo === undefined) grupos.push((grupo = { modelo, esforcos: [] }))
    if (!grupo.esforcos.includes(esforco)) grupo.esforcos.push(esforco)
  }
  const posicao = (e: string) => (ORDEM_DOS_ESFORCOS.indexOf(e) + 1 || 99)
  for (const g of grupos) g.esforcos.sort((a, b) => posicao(a) - posicao(b))
  return grupos
}

function secaoDe(texto: string, titulo: RegExp): string {
  return texto.split(/^##\s+/m).find(s => titulo.test(s)) ?? ''
}

function campoDe(secao: string, nome: string): string | undefined {
  const valor = secao.match(new RegExp(`^\\s*-?\\s*${nome}\\s*:\\s*(.+)$`, 'im'))?.[1]
  return valor?.replace(/\s*\([^)]*\)\s*$/, '').trim().toLowerCase()
}

export function motores(operacao: string, ferramentas: string): { subagentes: string; modelos: string; grupos: GrupoDeModelo[] } {
  const configuracao = secaoDe(operacao, /^configura/i)
  const antigo = secaoDe(ferramentas, /^motores\b/i)
  const campo = (nome: string) => campoDe(configuracao, nome) ?? campoDe(antigo, nome) ?? ''
  const sub = campo('subagentes')
  const mod = campo('modelos')
  const secao = campoDe(configuracao, 'modelos') !== undefined ? configuracao : antigo
  const modelos = mod.startsWith('setup') ? 'custom' : 'default'
  const conta = sub.match(/^cli\s+([a-z0-9][a-z0-9-]*)/)?.[1]
  return {
    subagentes: conta !== undefined ? `CLI (${conta})`
      : /^cli\b/.test(sub) ? 'CLI (auto)'
      : sub.startsWith('pergunt') ? 'ask each time'
      : 'App',
    modelos,
    grupos: modelos === 'custom' ? gruposDoSetup(secao) : modelos === 'default' ? PADRAO_DO_KIT : [],
  }
}
