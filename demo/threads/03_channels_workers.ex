-- Demo 03: Pool de Workers com Canais Estilo Go + Logger via Mailbox + shared_add
-- Demonstra o fluxo completo da Opcao C:
--   - Canal buffered para fila de tarefas (jobs)
--   - Canal unbuffered (rendezvous) para sinalizar conclusao
--   - Thread logger dedicada consumindo sua mailbox (thread_recv)
--   - Progresso atomico via shared_add()

include std/io.e
include std/thread.e

atom jobs      = chan_create(8)
atom done_ch   = chan_create(0) -- unbuffered (rendezvous)
atom progresso = shared_create(0)
atom cancelar  = shared_create(0)
atom io_mtx    = mutex_create()
atom logger_id = 0

procedure logger_thread()
	while 1 do
		object msg = thread_recv()
		if equal(msg, "FIM") then
			exit
		end if
		mutex_lock(io_mtx)
		printf(1, "[LOG] %s\n", {msg})
		mutex_unlock(io_mtx)
	end while
end procedure

function worker(integer id)
	integer feitos = 0
	while 1 do
		if shared_get(cancelar) then
			exit
		end if
		sequence item = chan_recv(jobs)
		if item[1] != CHAN_OK then
			exit
		end if

		integer n = item[2]
		integer sq = n * n
		atom total = shared_add(progresso, 1)

		integer ignored = thread_send(logger_id,
			sprintf("Worker %d processou %d -> %d (total=%d)", {id, n, sq, total}))
		if ignored then end if

		feitos += 1
		thread_yield()
	end while
	-- Sinaliza no canal unbuffered que este worker terminou
	integer s = chan_send(done_ch, {id, feitos})
	if s then end if
	return feitos
end function

printf(1, "=== Demo 03: Pool de Workers com Canais & Mailbox ===\n")

-- Cria logger primeiro para que o snapshot dos workers ja conheca logger_id
logger_id = thread_create(routine_id("logger_thread"), {}, 1)

sequence workers = {}
for i = 1 to 3 do
	workers = append(workers, thread_create(routine_id("worker"), {i}, 1))
end for

-- Envia 12 tarefas pelo canal buffered e fecha
for n = 1 to 12 do
	integer st = chan_send(jobs, n)
	if st != CHAN_OK then
		printf(2, "Erro ao enviar tarefa %d\n", {n})
	end if
end for
chan_close(jobs)

-- Recebe sinal de rendezvous de cada um dos 3 workers
integer soma_feitos = 0
for i = 1 to 3 do
	sequence ack = chan_recv(done_ch)
	if ack[1] = CHAN_OK then
		soma_feitos += ack[2][2]
	end if
end for

-- Coleta retornos dos workers
for i = 1 to length(workers) do
	sequence res = thread_join(workers[i])
	mutex_lock(io_mtx)
	printf(1, "[main] worker %d join: ok=%d feitos=%d\n", {i, res[1], res[2]})
	mutex_unlock(io_mtx)
end for

-- Encerra o logger enviando sentinela "FIM" pela mailbox
integer ok_log = thread_send(logger_id, "FIM")
if ok_log then end if
sequence log_res = thread_join(logger_id)
if log_res[1] != JOIN_OK then
	printf(2, "Erro no logger: %s\n", {log_res[2]})
end if

printf(1, "\nTotal processado (shared_get=%d, soma_feitos=%d, esperado=12)\n",
	{shared_get(progresso), soma_feitos})

chan_destroy(jobs)
chan_destroy(done_ch)
shared_destroy(progresso)
shared_destroy(cancelar)
mutex_destroy(io_mtx)
printf(1, "=== Fim Demo 03 ===\n")
