// Testa o arquivo firestore.rules no emulador local do Firestore.
// Contas fictícias: "conta-a" e "conta-b". Nenhum dado real é usado.
// Executar na raiz do projeto:
//   firebase emulators:exec --only firestore --project demo-serralheria-pro "npm --prefix firestore_rules_test test"
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, collection, getDocs } from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-serralheria-pro',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(async () => env?.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  // Dados iniciais gravados sem passar pelas regras.
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/conta-b'), { criado: true });
    await setDoc(doc(db, 'users/conta-b/clients/1'), { name: 'Cliente da conta B' });
    await setDoc(doc(db, 'users/conta-b/budgets/1'), { clientName: 'Cliente da conta B' });
  });
});

const dbDe = (uid) => env.authenticatedContext(uid).firestore();
const dbSemLogin = () => env.unauthenticatedContext().firestore();

test('conta A lê e grava o próprio documento e as subcoleções', async () => {
  const db = dbDe('conta-a');
  await assertSucceeds(setDoc(doc(db, 'users/conta-a'), { criado: true }));
  await assertSucceeds(getDoc(doc(db, 'users/conta-a')));
  await assertSucceeds(setDoc(doc(db, 'users/conta-a/clients/1'), { name: 'Cliente A' }));
  await assertSucceeds(getDocs(collection(db, 'users/conta-a/clients')));
  await assertSucceeds(setDoc(doc(db, 'users/conta-a/settings/counters'), { budgets2026: 1 }));
});

test('conta A não lê nem grava os dados da conta B', async () => {
  const db = dbDe('conta-a');
  await assertFails(getDoc(doc(db, 'users/conta-b')));
  await assertFails(setDoc(doc(db, 'users/conta-b'), { invadido: true }));
  await assertFails(getDoc(doc(db, 'users/conta-b/clients/1')));
  await assertFails(getDocs(collection(db, 'users/conta-b/clients')));
  await assertFails(setDoc(doc(db, 'users/conta-b/budgets/1'), { clientName: 'alterado' }));
});

test('acesso sem login é recusado', async () => {
  const db = dbSemLogin();
  await assertFails(getDoc(doc(db, 'users/conta-b')));
  await assertFails(getDoc(doc(db, 'users/conta-b/clients/1')));
  await assertFails(setDoc(doc(db, 'users/conta-a/clients/1'), { name: 'x' }));
});

test('coleções fora de users são recusadas', async () => {
  const db = dbDe('conta-a');
  await assertFails(getDoc(doc(db, 'outra/qualquer')));
  await assertFails(setDoc(doc(db, 'outra/qualquer'), { x: 1 }));
});
