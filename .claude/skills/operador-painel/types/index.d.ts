export type Configuracao = { nome: string; ligado: boolean; detalhe?: string }

export type GrupoDeModelo = { modelo: string; esforcos: string[] }

export type Painel = {
  configuracoes: Configuracao[]
  subagentes: string
  modelos: string
  grupos: GrupoDeModelo[]
  turnos: number
  contexto: number | null
}

declare module 'claude-code' {
  interface PluginState {
    'operador-painel': { painel: Painel | null }
  }
}
