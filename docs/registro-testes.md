# Registro dos testes do Serralheria Pro

Registro das execuções citadas no artigo final (seções 6.4 e 7.3). As contas e os dados usados nos testes são fictícios.

## Ambiente

| Item | Valor |
|---|---|
| Data das execuções | 28/11/2026 |
| Revisão do código testada | `17a87e3` (branch `main`) |
| Flutter | 3.44.0 (canal stable) |
| Dart | 3.12.0 |
| Firebase CLI (emulador) | 15.28.2 |
| `@firebase/rules-unit-testing` | 4.0.1 |
| Node.js | 20.17.0 |
| Sistema | Windows 11 |

## 1. Testes automatizados do aplicativo

Comando, na raiz do projeto:

```
flutter test --reporter expanded
```

Resultado: **23 testes, 23 passaram, 0 falharam.**

| Arquivo | Tipo | Caso | Resultado |
|---|---|---|---|
| `test/core/validation/form_validators_test.dart` | Unidade | valida campos obrigatórios | Passou |
| | Unidade | valida e-mail | Passou |
| | Unidade | não aceita números negativos | Passou |
| `test/domain/services/budget_calculator_test.dart` | Unidade | aplica margem, desconto e adicional | Passou |
| | Unidade | impede valores negativos | Passou |
| | Unidade | total nunca fica negativo | Passou |
| `test/domain/services/budget_share_service_test.dart` | Unidade | adiciona o código do Brasil ao telefone local | Passou |
| | Unidade | preserva telefone com código do país | Passou |
| | Unidade | rejeita telefone incompleto | Passou |
| `test/domain/services/margin_suggestion_service_test.dart` | Unidade | calcula média e mediana somente dos aprovados | Passou |
| | Unidade | prioriza serviços semelhantes com três registros | Passou |
| | Unidade | não sugere com histórico insuficiente | Passou |
| `test/domain/services/stock_movement_service_test.dart` | Unidade | calcula entrada e saída | Passou |
| | Unidade | impede estoque negativo | Passou |
| | Unidade | impede quantidade zero | Passou |
| `test/models/budget_test.dart` | Unidade | orçamento antigo recebe item de compatibilidade | Passou |
| | Unidade | serialização local preserva os itens | Passou |
| | Unidade | JSON antigo inválido não impede abrir o orçamento | Passou |
| `test/models/schedule_item_test.dart` | Unidade | converte data e horário padronizados | Passou |
| | Unidade | converte estados antigos | Passou |
| | Unidade | data inválida não causa exceção | Passou |
| `test/screens/schedule_screen_test.dart` | Widget | compromisso novo fica visível depois de salvar (sem aviso em tempo real) | Passou |
| | Widget | compromisso novo fica visível depois de salvar (com aviso em tempo real) | Passou |

Observações:

- Os 21 testes de unidade verificam regras isoladas, sem banco de dados nem tela.
- Os 2 testes de widget foram criados depois da sessão do participante P4 (commit `17a87e3`) e estão incluídos nos 23. Eles usam um repositório em memória no lugar do Firebase.
- Nenhum teste do aplicativo usa o Firebase real ou o emulador. A integração entre os módulos e com o Firebase foi verificada manualmente no aparelho.

## 2. Análise estática

Comando, na raiz do projeto:

```
flutter analyze
```

Resultado: **No issues found!** (nenhum problema encontrado).

## 3. Regras de segurança do Cloud Firestore

Arquivo testado: [`firestore.rules`](../firestore.rules), na mesma revisão. Testes em [`firestore_rules_test/rules.test.mjs`](../firestore_rules_test/rules.test.mjs), executados no **emulador local** do Firestore, com duas contas fictícias (`conta-a` e `conta-b`) e um acesso sem login.

Comandos, na raiz do projeto:

```
npm --prefix firestore_rules_test install
firebase emulators:exec --only firestore --project demo-serralheria-pro "npm --prefix firestore_rules_test test"
```

Resultado: **4 testes, 4 passaram, 0 falharam.**

| Caso | Resultado esperado | Resultado obtido |
|---|---|---|
| Conta A lê e grava o próprio documento `users/conta-a` e as subcoleções (clientes, contador) | Permitido | Passou |
| Conta A tenta ler e gravar `users/conta-b` e as subcoleções da conta B | Recusado | Passou |
| Acesso sem login a `users/...` e às subcoleções | Recusado | Passou |
| Conta A tenta ler e gravar uma coleção fora de `users` | Recusado | Passou |

Limitação: o teste verifica o arquivo de regras do repositório no emulador. A publicação dessas mesmas regras no projeto Firebase em produção não foi conferida por este registro.
