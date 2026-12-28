# EXPLICACAO — BAPI de pedido de compra, conceito a conceito

Roteiro pra replicar sozinho, ancorado no que você já domina de SQL/Python. A ideia central numa frase: **BAPI é uma API transacional que não levanta exceção — ela devolve uma tabela de mensagens, e quem chama decide commit ou rollback.**

## 1. O mapa mental (Python/SQL → ABAP)

| Você já conhece | Equivalente aqui |
|---|---|
| `INSERT` dentro de transação, `conn.commit()` / `conn.rollback()` | `BAPI_PO_CREATE1` monta o documento na LUW; `BAPI_TRANSACTION_COMMIT`/`ROLLBACK` fecham a transação |
| Dry-run / `EXPLAIN` / `BEGIN; ...; ROLLBACK;` pra testar escrita | `TESTRUN = 'X'`: o standard roda todas as checagens e não persiste |
| API que retorna `200` com `{"errors": [...]}` no corpo | BAPI retorna "normal" (`sy-subrc = 0`) com a recusa dentro do `BAPIRET2` |
| Validação de request (pydantic) antes de chamar o serviço | `ZCL_MM_PO_CREATE_VALIDATOR` antes da BAPI |
| Injetar um client fake nos testes (`unittest.mock`) | `ZIF_MM_PO_BAPI_GATEWAY` + `lcl_fake_gateway` nos testes |
| DTO de entrada ≠ payload da API externa | `ty_request` (domínio) ≠ `ty_payload` (gateway), mapper no meio |
| PATCH com campos opcionais: "não mandei" ≠ "mande null" | Estruturas X: flag em branco = "ignore este campo" |

## 2. Por que `sy-subrc` não prova nada aqui

Em Open SQL, `sy-subrc` depois do `SELECT` diz se achou linha. Numa BAPI de criação, a chamada quase sempre "funciona" no sentido de executar — quem diz se o documento foi aceito é a tabela `RETURN` (`BAPIRET2`): cada linha tem `TYPE` (`S` sucesso, `I` info, `W` warning, `E` erro, `A` abort), `ID`/`NUMBER` da mensagem e o texto.

O bug clássico de quem está começando: chamar a BAPI, ver `sy-subrc = 0`, dar commit — e criar pedido errado ou meio-pedido. Por isso existe `ZCL_MM_BAPIRET2_INTERPRETER`: uma função pura que transforma a tabela num veredito único, e o serviço só commita com veredito limpo. Detalhe de desenho: tipo de mensagem desconhecido conta como erro. Em Python seria o mesmo fail-closed de um `match` com `case _: raise` em vez de `case _: pass`.

## 3. As estruturas X (o conceito mais SAP deste projeto)

Para cada estrutura de dados (`POHEADER`, `POITEM`, `POSCHEDULE`) existe uma gêmea com X no nome (`POHEADERX`, `POITEMX`, `POSCHEDULEX`). Os campos da gêmea não carregam valor, carregam **intenção**: `'X'` = "o campo correspondente tem valor, use"; branco = "ignore o que estiver lá".

Sem `POITEMX-NET_PRICE = 'X'`, seu `NET_PRICE` é ignorado em silêncio e o pedido nasce com o preço proposto pelo standard. É o equivalente ABAP da diferença entre "campo ausente" e "campo presente" num JSON — só que aqui a presença é declarada numa estrutura separada, campo a campo. No gateway, cada bloco que preenche dado preenche a flag junto, pra nunca dessincronizar.

E a data de entrega não mora no item: mora na **linha de remessa** (`POSCHEDULE`), porque um item pode ter várias entregas parciais. Aqui é uma linha por item, mas a estrutura já é a real.

## 4. A sequência do serviço, e o porquê de cada passo

`ZCL_MM_PO_CREATE_SERVICE->run`, na ordem:

1. **Validar** — erro estrutural (sem fornecedor, quantidade zero, entrega antes do documento) volta como lista completa, sem gastar chamada. Igual validar o body antes de bater na API: barato, local, tudo de uma vez.
2. **Test-run sempre** — mesmo em modo criação. É a checagem do standard contra customizing e dados mestres (fornecedor existe? material/centro válidos?) sem persistir. Se recusar aqui, rollback pra limpar a LUW e fim — nenhum documento nasceu.
3. **Modo teste para aqui** — status `TESTRUN_OK`, rollback, nada criado. É o default da tela.
4. **Criar** — segunda chamada, `TESTRUN` desligado. Erro no `BAPIRET2` **ou** número de pedido vazio = rollback + `CREATE_FAILED`. O "ou vazio" é fail-closed: sucesso sem documento não é sucesso.
5. **Commit aguardado** — `BAPI_TRANSACTION_COMMIT` com `WAIT = 'X'`, pra falha de update aparecer pra você e não depois no `SM13`. E o retorno do commit passa pelo mesmo interpretador: commit que falha é status próprio (`COMMIT_FAILED`), não sucesso disfarçado.

Repara que warning (`W`) não bloqueia em nenhum passo, mas também nunca some: ele volta no `verdict`/`returns` pro chamador mostrar. Engolir warning do standard é como ignorar `DeprecationWarning` em produção — um dia ele era o aviso importante.

## 5. Idempotência: o que a BAPI não te dá

Nos seus projetos Python, ingestão idempotente é princípio. Aqui, honestidade: `BAPI_PO_CREATE1` **não tem chave de idempotência**. Chamou criar duas vezes, dois pedidos. As travas desta camada são test-run primeiro, modo explícito e confirmação na tela. Deduplicação de verdade (checar se já existe pedido pra aquela referência externa antes de criar) é desenho de processo num sistema real — está declarado no README em vez de fingido no código. Saber onde a garantia acaba é parte do nível.

## 6. Roteiro de replicação

1. Comece pelo interpretador: tabela de retornos entra, veredito sai. Testa `E`, `A`, `W`, `S`, tipo desconhecido e tabela vazia. É a peça menor e a mais importante.
2. Validador: obrigatórios, positivos, data de entrega. Erros como tabela, nunca exceção — quem digitou corrige tudo numa passada.
3. Mapper: numeração 10/20/30 e normalização de códigos. Função pura, teste trivial.
4. Interface do gateway com os tipos Z. Nada de DDIC acima dela.
5. Serviço com fake nos testes: afirma a **sequência de chamadas** (test-run 1×, create 0× quando test-run falha, commit só no sucesso, rollback em erro). É aqui que o contrato transacional vira prova.
6. Gateway real por último: estruturas, X-flags, schedule lines, `CALL FUNCTION`. É a única parte que só um sistema SAP valida de verdade.
7. Relatório fino: tela, test-only default, confirmação, ALV. Se alguma regra aparecer nele, ela está no lugar errado.

## 7. Perguntas que um entrevistador SAP faria (e onde estão as respostas)

- "A BAPI retornou `sy-subrc = 0`, criou?" → Não necessariamente; lê o `BAPIRET2` (§2).
- "Preenchi o preço e o pedido nasceu com outro valor, por quê?" → Faltou a flag na estrutura X (§3).
- "Precisa de commit depois de BAPI?" → Precisa, explícito, e só com retorno limpo; sem commit a LUW se perde (§4).
- "Como você testa isso sem sistema?" → Interface + fake afirmando o contrato de chamadas; o que falta (ativação, DDIC) declarado (§6).
- "E se chamarem duas vezes?" → Dois pedidos; BAPI não é idempotente, e o desenho admite isso (§5).
