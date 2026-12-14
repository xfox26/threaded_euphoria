-- Demo 04: Captura Isolada de Erros em Threads Filhas (THREAD_CRASH_ISOLATE)
-- Demonstra:
--   - Quando uma thread filha gera erro fatal de runtime (ex.: divisao por zero ou
--     acesso fora dos limites), o processo NAO cai.
--   - A thread principal recebe {JOIN_ERROR, mensagem_erro} via thread_join().
--   - Outras threads continuam executando normalmente em paralelo.

include std/io.e
include std/error.e
include std/thread.e

function worker_seguro(integer a, integer b)
	thread_sleep(0.03)
	return a + b
end function

function worker_div_zero(integer x)
	integer zero = 0
	return x / zero -- erro fatal capturado pela thread!
end function

function worker_crash_explicito()
	-- Erro disparado explicitamente com crash() (funciona igual no eui e no euc otimizado)
	crash("falha simulada ao processar dados")
	return 0
end function

printf(1, "=== Demo 04: Isolamento de Erros em Threads ===\n")
printf(1, "Politica atual = %d (THREAD_CRASH_ISOLATE=%d)\n\n",
	{thread_get_crash_policy(), THREAD_CRASH_ISOLATE})

atom t_ok    = thread_create(routine_id("worker_seguro"), {20, 22}, 1)
atom t_div   = thread_create(routine_id("worker_div_zero"), {100}, 1)
atom t_crash = thread_create(routine_id("worker_crash_explicito"), {}, 1)

sequence r_ok    = thread_join(t_ok)
sequence r_div   = thread_join(t_div)
sequence r_crash = thread_join(t_crash)

printf(1, "1) worker_seguro:          status=%d (JOIN_OK=%d)    resultado=%d\n",
	{r_ok[1], JOIN_OK, r_ok[2]})
printf(1, "2) worker_div_zero:        status=%d (JOIN_ERROR=%d) erro=\"%s\"\n",
	{r_div[1], JOIN_ERROR, r_div[2]})
printf(1, "3) worker_crash_explicito: status=%d (JOIN_ERROR=%d) erro=\"%s\"\n",
	{r_crash[1], JOIN_ERROR, r_crash[2]})

printf(1, "\nA thread principal continuou viva e concluiu normalmente!\n")
printf(1, "=== Fim Demo 04 ===\n")
