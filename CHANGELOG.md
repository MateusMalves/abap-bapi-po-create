# Changelog

## 0.1.0 — 2026-12-28

- Degrau BAPI/módulo de função da trilha SAP ABAP: criação de pedido de compra via `BAPI_PO_CREATE1` com test-run sempre primeiro, interpretação de `BAPIRET2` (nunca `sy-subrc`) e `BAPI_TRANSACTION_COMMIT`/`ROLLBACK` explícitos.
- Validador puro `ZCL_MM_PO_CREATE_VALIDATOR`, mapper `ZCL_MM_PO_CREATE_MAPPER` (itens 10/20/30, códigos normalizados), interpretador fail-closed `ZCL_MM_BAPIRET2_INTERPRETER`, gateway atrás de interface `ZIF_MM_PO_BAPI_GATEWAY` (único ponto que chama o standard, estruturas X incluídas), orquestração `ZCL_MM_PO_CREATE_SERVICE` e relatório fino `ZMM_PO_CREATE_BAPI` (test-only por padrão, confirmação antes de criar).
- 24 testes ABAP Unit (interpretador, validador/mapper, serviço com fake gateway afirmando o contrato transacional).
- abaplint 0 issues local e na CI; nada ativado/executado em sistema SAP (sem sistema de prática ligado) — campos DDIC a confirmar na ativação.
