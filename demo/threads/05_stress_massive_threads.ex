-- Demo 05: Stress Test com Criacao Massiva de Threads Nativos
--
-- Demonstra e valida sob carga pesada:
--   Fase 1: Rajada massiva de criacao/execucao/join (padrao: 160 threads em ondas de 32)
--           exercitando CPU, alocacao/slice de sequences, sprintf() concorrente e shared_add().
--   Fase 2: Tempestade de canais + mailbox + mutex (16 produtores + 16 consumidores = 32 threads
--           simultaneas trocando 16.000 mensagens complexas com verificacao exata de checksum).
--   Fase 3: Isolamento concorrente de falhas sob carga (16 threads simultaneas: 8 OK + 8 crash).
--
-- Uso opcional via linha de comando:
--   eui -i include demo/threads/05_stress_massive_threads.ex [ondas] [threads_por_onda]
--   Ex.: ... 05_stress_massive_threads.ex 10 40   (400 threads no total, 40 simultaneas)

include std/io.e
include std/error.e
include std/get.e
include std/thread.e

-- Parametros configuraveis (padrao rapido ~1-2s em Linux e Windows)
integer WAVES            = 5
integer THREADS_PER_WAVE = 32
integer N_PRODUCERS      = 16
integer N_CONSUMERS      = 16
integer MSGS_PER_PROD    = 1000 -- 16 * 1000 = 16.000 mensagens pelo canal

-- Permite sobrescrever ondas e threads_por_onda via argumentos de CLI
sequence cmd = command_line()
if length(cmd) >= 3 then
	sequence v = value(cmd[3])
	if v[1] = GET_SUCCESS and integer(v[2]) and v[2] >= 1 then
		WAVES = v[2]
	end if
end if
if length(cmd) >= 4 then
	sequence v = value(cmd[4])
	if v[1] = GET_SUCCESS and integer(v[2]) and v[2] >= 1 then
		THREADS_PER_WAVE = v[2]
	end if
end if

-- Handles compartilhados entre threads (copiados no snapshot no spawn)
atom g_total_ops   = shared_create(0)
atom g_chan_sum    = shared_create(0)
atom g_chan_count  = shared_create(0)
atom g_work_chan   = chan_create(32)
atom g_stats_mtx   = mutex_create()

-- ============================================================================
-- Fase 1: Worker intensivo (CPU + sequences + slice + sprintf + shared_add)
-- ============================================================================
function burst_worker(integer global_id, integer work_iters)
	atom acc = 0
	sequence buf = repeat(0, 64)

	for i = 1 to work_iters do
		integer idx = remainder(i, 64) + 1
		buf[idx] = global_id + i
		acc += buf[idx]
	end for

	-- Exercita RHS_Slice, alocacao de strings e sprintf() concorrente
	sequence sub = buf[10..25]
	sequence tag = sprintf("W#%d:len=%d:first=%d", {global_id, length(sub), sub[1]})

	atom ops = shared_add(g_total_ops, work_iters)
	if ops < 0 then
		return {-1, "overflow"}
	end if

	return {global_id, acc, length(tag)}
end function

-- ============================================================================
-- Fase 2: Produtores e Consumidores em tempestade de canal + mailbox
-- ============================================================================
procedure producer_worker(integer prod_id, integer count)
	for i = 1 to count do
		integer val = (prod_id - 1) * count + i
		sequence payload = {prod_id, val, sprintf("p%d-m%d", {prod_id, i})}
		integer st = chan_send(g_work_chan, payload)
		if st != CHAN_OK then
			exit
		end if
	end for
end procedure

procedure consumer_worker(integer cons_id)
	atom local_sum = 0
	integer local_cnt = 0

	while 1 do
		sequence item = chan_recv(g_work_chan)
		if item[1] != CHAN_OK then
			exit
		end if
		sequence payload = item[2]
		local_sum += payload[2]
		local_cnt += 1
	end while

	-- Acumula nos contadores compartilhados atomicos
	atom s1 = shared_add(g_chan_sum, local_sum)
	atom s2 = shared_add(g_chan_count, local_cnt)
	if s1 < 0 or s2 < 0 then end if

	-- Envia resumo pela mailbox direta da thread principal (tid = 0)
	integer sent = thread_send(0, {cons_id, local_cnt, local_sum})
	if not sent then
		mutex_lock(g_stats_mtx)
		printf(2, "[ERRO] consumer %d falhou ao enviar mailbox\n", {cons_id})
		mutex_unlock(g_stats_mtx)
	end if
end procedure

-- ============================================================================
-- Fase 3: Workers mistos (metade OK, metade erro fatal isolado)
-- ============================================================================
function mixed_worker(integer id, integer should_fail)
	thread_sleep(0.01)
	if should_fail then
		if remainder(id, 2) = 0 then
			integer z = 0
			return id / z
		else
			crash(sprintf("falha controlada no worker #%d", {id}))
		end if
	end if
	return id * 100
end function

-- ============================================================================
-- Execucao Principal
-- ============================================================================
integer total_burst_threads = WAVES * THREADS_PER_WAVE
integer work_iters = 500
integer failures = 0

printf(1, "=================================================================\n")
printf(1, "  Demo 05: Stress Test Massivo de Threads (Threaded Euphoria)\n")
printf(1, "=================================================================\n")
printf(1, "CPUs logicas disponiveis: %d\n", {thread_cpu_count()})
printf(1, "Configuracao Fase 1: %d ondas x %d threads simultaneas = %d threads\n",
	{WAVES, THREADS_PER_WAVE, total_burst_threads})
printf(1, "Configuracao Fase 2: %d produtores + %d consumidores = %d mensagens\n\n",
	{N_PRODUCERS, N_CONSUMERS, N_PRODUCERS * MSGS_PER_PROD})

-- --- FASE 1 ---
atom t0 = time()
integer ok_count = 0
integer seq_id = 0

for w = 1 to WAVES do
	sequence wave_tids = {}
	for k = 1 to THREADS_PER_WAVE do
		seq_id += 1
		wave_tids = append(wave_tids,
			thread_create(routine_id("burst_worker"), {seq_id, work_iters}, 1))
	end for

	for k = 1 to length(wave_tids) do
		sequence r = thread_join(wave_tids[k])
		if r[1] = JOIN_OK and sequence(r[2]) and length(r[2]) = 3 and r[2][3] > 0 then
			ok_count += 1
		else
			failures += 1
			printf(2, "  [FAIL] wave %d worker %d -> status=%d\n", {w, k, r[1]})
		end if
	end for
	printf(1, "  [Fase 1] Onda %d/%d concluida (%d/%d threads OK, ops acumuladas=%d)\n",
		{w, WAVES, ok_count, total_burst_threads, shared_get(g_total_ops)})
end for

atom dt1 = time() - t0
if dt1 <= 0 then dt1 = 0.0001 end if
atom expected_ops = total_burst_threads * work_iters
if shared_get(g_total_ops) != expected_ops then
	failures += 1
	printf(2, "  [FAIL] g_total_ops=%d != esperado %d\n", {shared_get(g_total_ops), expected_ops})
end if
printf(1, "=> Fase 1: %d threads em %.3fs (%.1f threads/s) | shared_ops=%d [OK]\n\n",
	{ok_count, dt1, ok_count / dt1, shared_get(g_total_ops)})

-- --- FASE 2 ---
atom t1 = time()
sequence cons_tids = {}
sequence prod_tids = {}

for c = 1 to N_CONSUMERS do
	cons_tids = append(cons_tids,
		thread_create(routine_id("consumer_worker"), {c}, 1))
end for
for p = 1 to N_PRODUCERS do
	prod_tids = append(prod_tids,
		thread_create(routine_id("producer_worker"), {p, MSGS_PER_PROD}, 1))
end for

-- Aguarda produtores terminarem e fecha o canal
for p = 1 to length(prod_tids) do
	sequence r = thread_join(prod_tids[p])
	if r[1] != JOIN_OK then
		failures += 1
	end if
end for
chan_close(g_work_chan)

-- Coleta os relatorios dos consumidores pela mailbox da main (tid = 0)
atom mb_total_cnt = 0
atom mb_total_sum = 0
for c = 1 to N_CONSUMERS do
	sequence rep = thread_recv()
	mb_total_cnt += rep[2]
	mb_total_sum += rep[3]
end for

for c = 1 to length(cons_tids) do
	sequence r = thread_join(cons_tids[c])
	if r[1] != JOIN_OK then
		failures += 1
	end if
end for

atom dt2 = time() - t1
if dt2 <= 0 then dt2 = 0.0001 end if

atom expected_msgs = N_PRODUCERS * MSGS_PER_PROD
-- Soma aritmetica de 1..expected_msgs = N * (N + 1) / 2
atom expected_sum = (expected_msgs * (expected_msgs + 1)) / 2

if shared_get(g_chan_count) != expected_msgs or mb_total_cnt != expected_msgs or
   shared_get(g_chan_sum) != expected_sum or mb_total_sum != expected_sum then
	failures += 1
	printf(2, "  [FAIL] Fase 2 checksum divergente! cnt=%d/%d sum=%.0f/%.0f\n",
		{shared_get(g_chan_count), expected_msgs, shared_get(g_chan_sum), expected_sum})
end if
printf(1, "=> Fase 2: %d msgs (32 threads simultaneas) em %.3fs (%.0f msgs/s)\n",
	{expected_msgs, dt2, expected_msgs / dt2})
printf(1, "   Checksum canal=%.0f | mailbox=%.0f | esperado=%.0f [OK]\n\n",
	{shared_get(g_chan_sum), mb_total_sum, expected_sum})

-- --- FASE 3 ---
atom t2 = time()
sequence mix_tids = {}
for i = 1 to 16 do
	integer fail_flag = (i > 8)
	mix_tids = append(mix_tids,
		thread_create(routine_id("mixed_worker"), {i, fail_flag}, 1))
end for

integer mix_ok = 0
integer mix_err = 0
for i = 1 to 16 do
	sequence r = thread_join(mix_tids[i])
	if i <= 8 then
		if r[1] = JOIN_OK and r[2] = i * 100 then
			mix_ok += 1
		else
			failures += 1
		end if
	else
		if r[1] = JOIN_ERROR and length(r[2]) > 0 then
			mix_err += 1
		else
			failures += 1
		end if
	end if
end for
atom dt3 = time() - t2
printf(1, "=> Fase 3: 16 threads mistas em %.3fs -> %d JOIN_OK, %d JOIN_ERROR isolados [OK]\n\n",
	{dt3, mix_ok, mix_err})

-- Limpeza
chan_destroy(g_work_chan)
shared_destroy(g_total_ops)
shared_destroy(g_chan_sum)
shared_destroy(g_chan_count)
mutex_destroy(g_stats_mtx)

integer total_threads_run = total_burst_threads + N_PRODUCERS + N_CONSUMERS + 16
atom total_dt = time() - t0
printf(1, "=================================================================\n")
if failures = 0 then
	printf(1, "  STRESS TEST APROVADO! %d threads executadas em %.3fs (0 falhas)\n",
		{total_threads_run, total_dt})
else
	printf(2, "  STRESS TEST FALHOU com %d erro(s)!\n", {failures})
	abort(1)
end if
printf(1, "=================================================================\n")
