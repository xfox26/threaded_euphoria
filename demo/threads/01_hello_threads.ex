-- Demo 01: Esqueleto basico de Threads Nativos em Threaded Euphoria
-- Demonstra:
--   - thread_create() suspensa (auto_start = 0) + thread_start()
--   - thread_create() imediata (auto_start = 1)
--   - Threads executando tanto procedure quanto function (com retorno)
--   - Isolamento de globais (snapshot no spawn: alterar na filha nao afeta a main)

include std/io.e
include std/thread.e

integer fator_global = 10

procedure saudacao(sequence nome)
	printf(1, "[tid=%d] Ola, %s! fator_global herdado = %d\n",
		{thread_self(), nome, fator_global})
	-- Alterar fator_global aqui so afeta esta thread (isolamento por thread)
	fator_global = 999
	thread_sleep(0.05)
	printf(1, "[tid=%d] Finalizando saudacao (meu fator_global = %d)\n",
		{thread_self(), fator_global})
end procedure

function calcular_quadrado(integer x)
	thread_sleep(0.05)
	return x * x * fator_global
end function

printf(1, "=== Demo 01: Hello Threads ===\n")
printf(1, "Main tid=%d | CPUs logicas=%d\n\n", {thread_self(), thread_cpu_count()})

-- 1) Estilo classico (espelha task_create): cria suspensa e inicia depois
atom t1 = thread_create(routine_id("saudacao"), {"Mundo"}, 0)
printf(1, "t1 criada (status=%d, esperado THREAD_SUSPENDED=%d)\n",
	{thread_status(t1), THREAD_SUSPENDED})

integer ok = thread_start(t1)
printf(1, "t1 iniciada (ok=%d)\n", {ok})

-- 2) Estilo 1 linha (auto_start = 1): ja nasce rodando e retorna valor!
atom t2 = thread_create(routine_id("calcular_quadrado"), {7}, 1)
atom t3 = thread_create(routine_id("calcular_quadrado"), {9}, 1)

-- 3) Aguarda e coleta os resultados
sequence r1 = thread_join(t1)
sequence r2 = thread_join(t2)
sequence r3 = thread_join(t3)

printf(1, "\nResultados:\n")
printf(1, "  t1 (procedure) -> status=%d valor=%d\n", {r1[1], r1[2]})
printf(1, "  t2 (7^2 * 10)  -> status=%d valor=%d\n", {r2[1], r2[2]})
printf(1, "  t3 (9^2 * 10)  -> status=%d valor=%d\n", {r3[1], r3[2]})
printf(1, "  fator_global na main (inalterado!) = %d\n", {fator_global})
printf(1, "=== Fim Demo 01 ===\n")
