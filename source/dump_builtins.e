-- (c) Copyright - See License.txt
--
--****
-- == dump_builtins.e: Export runtime keywords, types, and built-ins as JSON
--
-- Triggered via `--dump-builtins` / `-dump-builtins` in `eui` or `euc`.

ifdef ETYPE_CHECK then
	with type_check
elsedef
	without type_check
end ifdef

include std/sort.e
include euphoria/info.e
include euphoria/keywords.e as eukw

include global.e
include reswords.e
include keylist.e
include cominit.e
include error.e

function json_string_array(sequence items)
	sequence out = "["
	for i = 1 to length(items) do
		if i > 1 then
			out &= ","
		end if
		out &= "\"" & json_escape(items[i]) & "\""
	end for
	return out & "]"
end function

function json_int_array(sequence items)
	sequence out = "["
	for i = 1 to length(items) do
		if i > 1 then
			out &= ","
		end if
		out &= sprintf("%d", {items[i]})
	end for
	return out & "]"
end function

function format_builtin_entry(sequence rec)
	-- rec = {name, kind, arity, min_args, max_args, def_indices}
	return sprintf(
		"{\"name\":\"%s\",\"kind\":\"%s\",\"arity\":%d,\"min_args\":%d,\"max_args\":%d,\"default_arg_indices\":%s}",
		{
			json_escape(rec[1]),
			rec[2],
			rec[3],
			rec[4],
			rec[5],
			json_int_array(rec[6])
		})
end function

procedure dump_builtins_json()
	sequence kw_list = {}
	sequence type_list = {}
	sequence builtin_list = {}

	for i = 1 to length(keylist) do
		sequence kentry = keylist[i]
		sequence name = kentry[K_NAME]
		if equal(name, "<TopLevel>") then
			continue
		end if

		integer scope = kentry[K_SCOPE]
		integer tok = kentry[K_TOKEN]
		if scope = SC_KEYWORD then
			kw_list = append(kw_list, name)
		elsif scope = SC_PREDEF then
			integer arity = kentry[K_NUM_ARGS]
			sequence def_indices = {}
			if length(kentry) >= K_DEF_ARGS and sequence(kentry[K_DEF_ARGS]) and length(kentry[K_DEF_ARGS]) >= 3 then
				def_indices = kentry[K_DEF_ARGS][3]
			end if
			integer min_args = arity - length(def_indices)
			if min_args < 0 then
				min_args = 0
			end if

			if tok = TYPE then
				type_list = append(type_list, {name, "type", arity, min_args, arity, def_indices})
			elsif tok = FUNC then
				builtin_list = append(builtin_list, {name, "function", arity, min_args, arity, def_indices})
			elsif tok = PROC then
				builtin_list = append(builtin_list, {name, "procedure", arity, min_args, arity, def_indices})
			end if
		end if
	end for

	kw_list = sort(kw_list)
	type_list = sort(type_list)
	builtin_list = sort(builtin_list)

	sequence types_json = "["
	for i = 1 to length(type_list) do
		if i > 1 then
			types_json &= ","
		end if
		types_json &= format_builtin_entry(type_list[i])
	end for
	types_json &= "]"

	sequence builtins_json = "["
	for i = 1 to length(builtin_list) do
		if i > 1 then
			builtins_json &= ","
		end if
		builtins_json &= format_builtin_entry(builtin_list[i])
	end for
	builtins_json &= "]"

	sequence contextual = {"as", "namespace"}

	sequence json = sprintf(
		"{\"schema_version\":1,\"product\":\"Euphoria MT\",\"version\":\"%s\",\"tag\":\"%s\",\"keywords\":%s,\"contextual_keywords\":%s,\"types\":%s,\"builtins\":%s,\"stdlib_concurrency\":{\"routines\":%s,\"constants\":%s}}\n",
		{
			json_escape(info:version_string_short()),
			json_escape(info:version_tag()),
			json_string_array(kw_list),
			json_string_array(contextual),
			types_json,
			builtins_json,
			json_string_array(eukw:thread_routines),
			json_string_array(eukw:thread_constants)
		})

	puts(1, json)
end procedure

set_dump_builtins_rid(routine_id("dump_builtins_json"))
