-- Demo 02: Mailbox por Thread + Variaveis Compartilhadas (shared_*) + Mutex
-- Demonstra a ergonomia da Opcao C + shared_add:
--   - thread_send() / thread_recv() / thread_try_recv()
--   - shared_create() / shared_get() / shared_set() / shared_add() / shared_destroy()
--   - mutex_create() / mutex_lock() / mutex_unlock() / mutex_destroy()

include std/io.e
include std/thread.e

atom contador = shared_create(0)
atom status_texto = shared_create("iniciando")
atom print_mtx = mutex_create()

procedure worker_ator(integer id, integer iteracoes)
	for i = 1 to iteracoes do
		-- Soma atomica sem precisar de mutex manual!
		atom novo = shared_add(contador, 1)
		if remainder(i, 500) = 0 then
			mutex_lock(print_mtx)
			printf(1, "  [worker %d | tid=%d] progresso parcial: contador=%d\n",
				{id, thread_self(), novo})
			mutex_unlock(print_mtx)
		end if
	end for

	-- Envia relatorio diretamente para a mailbox da thread principal (tid = 0)
	integer sent = thread_send(0, {id, "concluido", iteracoes})
	if not sent then
		puts(2, "Falha ao enviar para main!\n")
	end if
end procedure

printf(1, "=== Demo 02: Mailbox & Shared Variables ===\n")
shared_set(status_texto, "executando 4 workers")
printf(1, "Status inicial: %s\n", {shared_get(status_texto)})

-- Inicia 4 workers fazendo 1000 incrementos atomicos cada (total esperado = 4000)
sequence tids = {}
for w = 1 to 4 do
	tids = append(tids, thread_create(routine_id("worker_ator"), {w, 1000}, 1))
end for

-- Main recebe os 4 relatorios pela sua propria mailbox (tid = 0)
for k = 1 to 4 do
	sequence msg = thread_recv()
	mutex_lock(print_mtx)
	printf(1, "[main] recebeu mailbox: worker=%d status=%s itens=%d\n", msg)
	mutex_unlock(print_mtx)
end for

-- Verifica que mailbox agora esta vazia via chamada nao-bloqueante
sequence check = thread_try_recv()
printf(1, "[main] thread_try_recv() apos drenar: status=%d (CHAN_EMPTY=%d)\n",
	{check[1], CHAN_EMPTY})

thread_join_all()
shared_set(status_texto, "finalizado")

printf(1, "Status final: %s | contador final = %d (esperado 4000)\n",
	{shared_get(status_texto), shared_get(contador)})

shared_destroy(contador)
shared_destroy(status_texto)
mutex_destroy(print_mtx)
printf(1, "=== Fim Demo 02 ===\n")
