# ABAP BAPI — Purchase Order Create Guard (MM)

Criação de pedido de compra via **`BAPI_PO_CREATE1`** com o fluxo completo que separa código de estudo de código que pode encostar num sistema: validação local antes da chamada, **test-run sempre primeiro** (`TESTRUN = 'X'`), leitura do **`BAPIRET2`** em vez de `sy-subrc`, e **`BAPI_TRANSACTION_COMMIT`/`ROLLBACK` explícitos** — commit só depois de criação limpa, rollback em qualquer erro.

Projeto da trilha SAP ABAP — degrau **BAPI/módulo de função**, depois da base clássica, CDS e upload/arquivo. SAP em formação, engenharia sênior: a bagagem de quem já escreveu cliente transacional em Python (dry-run, interpretação de resposta, commit/rollback conscientes) aplicada ao vocabulário ABAP, sem se vender como experiente em SAP.

## A pergunta que ele responde

> Este pedido pode ser criado — e se o standard recusar, exatamente por quê, sem deixar meia transação pendurada na LUW?

## O fluxo (a ordem é o ponto)

1. **Validar localmente** — pedido estruturalmente impossível nem chama a BAPI; todos os erros de uma vez, em linguagem de domínio.
2. **Test-run sempre**, mesmo quando o chamador pediu criação: a BAPI roda as checagens do standard (customizing, dados mestres) e não persiste nada.
3. **Criar de verdade** só depois de test-run limpo — e só em modo criação. Modo teste para no passo 2.
4. **Ler o `BAPIRET2`, nunca o `sy-subrc`** — `BAPI_PO_CREATE1` não levanta exceção quando recusa o documento; a recusa vem na tabela `RETURN` como tipo `E`/`A`, com `sy-subrc = 0`. Commit cego aqui é como documento meio-criado nasce.
5. **Commit explícito e aguardado** (`WAIT = 'X'`), com a tabela de retorno do próprio commit lida pelo mesmo interpretador. Erro em qualquer etapa = `BAPI_TRANSACTION_ROLLBACK`, sem commit. "Sucesso" sem número de pedido = falha (fail-closed).
6. **Warning não bloqueia, mas nunca é engolido** — viaja no resultado pro chamador mostrar.

## Camadas

| Objeto | Papel |
|---|---|
| `ZCL_MM_PO_CREATE_VALIDATOR` | Validação pura do pedido (obrigatórios, quantidade/preço positivos, entrega ≥ data do documento). Erro é **dado** (tabela), não exceção |
| `ZCL_MM_PO_CREATE_MAPPER` | Pedido de domínio → payload BAPI: numeração de item 10/20/30 e normalização de códigos (maiúsculas, trim) num lugar só |
| `ZCL_MM_BAPIRET2_INTERPRETER` | Tabela `BAPIRET2` → um veredito. `E`/`A` bloqueiam, `W` avisa, `S`/`I` ok, **tipo desconhecido bloqueia** (fail-closed) |
| `ZIF_MM_PO_BAPI_GATEWAY` | A costura com o standard: `create_po` (com test-run), `commit`, `rollback`. Tudo acima fala em tipos Z e é testável com fake |
| `ZCL_MM_PO_BAPI_GATEWAY` | Único lugar que chama `BAPI_PO_CREATE1`/`BAPI_TRANSACTION_*`, incluindo as **estruturas X** (`POHEADERX`/`POITEMX`/`POSCHEDULEX`): campo sem flag `X` é ignorado pelo standard, silenciosamente |
| `ZCL_MM_PO_CREATE_SERVICE` | Orquestração: validar → test-run → criar → commit/rollback. Status explícitos (`VALIDATION_FAILED`, `TESTRUN_FAILED`, `TESTRUN_OK`, `CREATE_FAILED`, `COMMIT_FAILED`, `CREATED`) |
| `ZMM_PO_CREATE_BAPI` | Relatório fino: tela de seleção, **test-only por padrão**, confirmação antes de criar, ALV de retornos/erros. Nenhuma regra mora nele |

## Conceitos demonstrados

- **BAPI não é exceção, é tabela de retorno** — o resultado mora no `BAPIRET2`; `sy-subrc` depois da chamada não prova nada
- **Estruturas X**: cada campo de dado exige sua flag `X` na estrutura paralela, senão o standard ignora o valor sem avisar (preço sem `POITEMX-NET_PRICE = 'X'` vira preço proposto)
- **Test-run como dry-run do standard** — mesma checagem, zero persistência; o equivalente ao `--dry-run`/`EXPLAIN` antes do `INSERT`
- **Transação explícita**: BAPI de criação não commita sozinha; sem commit a LUW se perde, com commit cego após erro persiste metade. Os dois extremos são bugs — o fluxo decide
- **Schedule line**: data de entrega e quantidade moram na linha de remessa (`POSCHEDULE`), não no item
- **Interface + fake**: a orquestração transacional inteira é provada em ABAP Unit sem sistema SAP — o fake registra cada chamada e os testes afirmam o contrato (commit só após criação limpa, rollback em erro, zero chamadas quando a validação barra)

## Estrutura

```
src/
  zif_mm_po_bapi_gateway.intf.abap              " costura com o standard
  zcl_mm_po_bapi_gateway.clas.abap              " BAPI_PO_CREATE1 + X-structures
  zcl_mm_po_create_validator.clas.abap          " validação pura
  zcl_mm_po_create_validator.clas.testclasses.abap   " 9 testes (+mapper)
  zcl_mm_po_create_mapper.clas.abap             " domínio -> payload
  zcl_mm_bapiret2_interpreter.clas.abap         " BAPIRET2 -> veredito
  zcl_mm_bapiret2_interpreter.clas.testclasses.abap  " 7 testes
  zcl_mm_po_create_service.clas.abap            " orquestração transacional
  zcl_mm_po_create_service.clas.testclasses.abap     " 8 testes (fake gateway)
  zmm_po_create_bapi.prog.abap                  " relatório fino + ALV
EXPLICACAO.md                                   " conceito a conceito, SQL/Python
CHANGELOG.md
abaplint.json                                   " lint estático
.github/workflows/abaplint.yml                  " CI: abaplint a cada push/PR
```

Nomes de arquivo no padrão abapGit, prontos para importar num sistema de prática.

## Validação — e o limite dela, dito plainamente

- Lint estático com [abaplint](https://abaplint.org): **0 issues** (local e na CI), sintaxe ABAP 7.54.
- **Nada foi ativado nem executado num sistema SAP** (produtivo nem de prática): não há sistema ligado neste ambiente. CI verde aqui significa ABAP bem-formado e parseável, **não** BAPI chamada nem pedido criado. Os 24 testes ABAP Unit também não rodaram.
- Os nomes de campo das estruturas DDIC (`BAPIMEPOHEADER`, `BAPIMEPOITEM`, `BAPIMEPOSCHEDULE` e suas X) seguem a interface publicada da `BAPI_PO_CREATE1` e **precisam ser confirmados na ativação** num sistema de prática — é exatamente o tipo de coisa que só um sistema real valida.
- Com um sistema de prática: importar via abapGit, ativar, rodar `ZMM_PO_CREATE_BAPI` em modo teste contra fornecedor/material existentes e rodar os testes.

## Limitações conhecidas

- **Sem idempotência, e sem fingir que tem.** `BAPI_PO_CREATE1` não tem chave de idempotência: chamar criar duas vezes cria dois pedidos. Test-run primeiro + modo explícito + confirmação são as travas desta camada; deduplicação contra referência externa é desenho de processo (checar antes de criar, em sistema real) — declarado aqui em vez de simulado.
- **Um tipo de pedido, sem conta contábil, sem condições além do preço líquido, uma linha de remessa por item.** `NB` padrão, sem item de serviço, sem `POACCOUNT`/`POCOND` — escopo declarado, não esquecimento.
- **Validação local não substitui a do standard**: fornecedor/material/centro existem? moeda no customizing? Quem responde é o test-run — por isso ele roda sempre.
- Sem checagem de autorização própria (`BAPI_PO_CREATE1` faz as dela) e sem log persistente de tentativas — num sistema real, trilha de auditoria entraria como camada separada.

> Honestidade de escopo: projeto de estudo da trilha SAP ABAP, de quem está estudando SAP ABAP/CDS/RAP (em formação, ainda sem trabalho em SAP) com experiência prévia longa em backend Python, banco de dados e DevOps/Cloud. Não executado em sistema SAP produtivo nem de prática.
