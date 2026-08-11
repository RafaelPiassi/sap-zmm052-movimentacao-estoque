# ZMM052 — Movimentação de materiais com estoque atual

Report ABAP (`ZMMR052`, transação `ZMM052`) para SAP ECC que lista **uma linha por movimento de material** — no estilo da MB51 — e agrega, em colunas, o **estoque atual** de cada material no momento da execução.

A MB51 mostra o movimento, mas não o saldo; a MB52 mostra o saldo, mas não o movimento. Este report responde às duas perguntas na mesma linha, e ainda resolve a **origem → destino** em nível de centro, local de negócio e depósito, o que a MB51 padrão não entrega de forma direta.

## O que traz

| Bloco | Colunas |
|---|---|
| Documento | Data do lançamento, nº do documento, ano, item, tipo de movimento + descrição, indicador E/S |
| Material | Material, descrição, grupo de material + descrição, quantidade, unidade, lote, valor |
| Origem | Centro, descrição, local de negócio + descrição, depósito |
| Destino | Centro, descrição, local de negócio + descrição, depósito |
| Parceiros | Cliente + nome, fornecedor + nome |
| Estoque (snapshot) | Livre (MARD), em controle de qualidade, bloqueado, em terceiros W (MSKU / MB58) |

O indicador **E/S** é derivado do `SHKZG` do item, de modo que a quantidade sai com o sinal correto para somatório direto no ALV.

## Tela de seleção

**Opções**
- `P_VARI` — variante de exibição do ALV
- `P_MAXREC` — limite de registros (default `999999`)

**Seleção** — `S_BUDAT` (data de lançamento, **obrigatório**), `S_BUKRS`, `S_BUPLA`, `S_WERKS`, `S_LGORT`, `S_MATNR`, `S_CHARG`, `S_MATKL`, `S_KUNNR`, `S_LIFNR`, `S_BWART`

**Estoque**
- `P_SOTERC` — trazer somente materiais com estoque em terceiros (W)

## Tabelas utilizadas

`MKPF` · `MSEG` · `MARA` · `MARD` · `MSKU` · `T001` · `T001W` · `T001K` · `J_1BBRANCH` · `T156T` · `MAKT` · `T023T` · `KNA1` · `LFA1`

## Instalação

1. **SE38** — criar o report `ZMMR052` e colar o conteúdo de [`ZMMR052.ABAP`](ZMMR052.ABAP).
2. **SE93** — criar a transação `ZMM052` apontando para o report.
3. Cadastrar os textos de seleção (**SE38 → Ir para → Elementos de texto → Textos de seleção**).
4. Ativar.

## Premissas do ambiente

Confirme antes de usar em produção — o report assume que:

- o **local de negócio** é derivado de `T001W-J_1BBRANCH`, com o centro recebedor vindo de `MSEG-UMWRK`. Se a determinação no seu ambiente for outra, ajuste a rotina de derivação;
- o **texto do tipo de movimento** vem de `T156T-LTEXT`.

## Compatibilidade

Escrito para **SAP ECC**. Em S/4HANA, `MARD`/`MCHB` continuam existindo como tabelas de compatibilidade, mas o acesso recomendado passa a ser via CDS de estoque (`I_MaterialStock` e correlatas) — a migração exigiria trocar a camada de seleção.

## Licença

MIT — veja [LICENSE](LICENSE).
