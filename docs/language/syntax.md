# Formal Syntax

This page summarizes Euphoria MT's grammar in BNF-style notation.

## Lexical Basics

```text
ALPHA      ::= ('a'..'z') | ('A'..'Z')
DIGIT      ::= ('0'..'9')
USCORE     ::= '_'
EOL        ::= newline character

IDENTIFIER ::= (ALPHA | USCORE) { ALPHA | DIGIT | USCORE }

EXPRESSION ::= NUMEXPR | STREXPR | SEQEXPR | BOOLEXPR
NUMEXPR    ::= atom-valued expression
STREXPR    ::= string-sequence expression
SEQEXPR    ::= sequence-valued expression
BOOLEXPR   ::= atom-valued expression (0 = false, non-zero = true)

BINARYEXPR ::= EXPRESSION BINOP EXPRESSION
BINOP      ::= 'and' | 'or' | 'xor' | '+' | '-' | '*' | '/' | '&'
             | '<' | '>' | '<=' | '>=' | '=' | '!='

UNARYEXPR  ::= UNARYOP EXPRESSION
UNARYOP    ::= 'not' | '-' | '+'

STMTBLK    ::= { STATEMENT }
LABEL      ::= 'label' STRINGLIT
LISTDELIM  ::= ','

STRINGLIT       ::= SIMPLESTRINGLIT | RAWSTRINGLIT | BINSTRINGLIT | HEXSTRINGLIT
SIMPLESTRINGLIT ::= '"' { CHAR | ESCCHAR } '"'
ESCCHAR         ::= '\' ( 't' | 'n' | 'r' | '\' | '"' | "'" | '0' | 'e' | 'E'
                        | 'b' BINDIGITS | 'x' HEX2 | 'u' HEX4 | 'U' HEX8 )
RAWSTRINGLIT    ::= DQRAWSTRING | BQRAWSTRING
DQRAWSTRING     ::= '"""' [ MARGINSTR ] { CHAR } '"""'
BQRAWSTRING     ::= '`'   [ MARGINSTR ] { CHAR } '`'
MARGINSTR       ::= '_' { '_' }

SCOPETYPE ::= 'global' | 'public' | 'export' | 'override'
DATATYPE  ::= 'atom' | 'integer' | 'sequence' | 'object' | IDENTIFIER
```

## Statement Categories

- **Directives:** `INCLUDESTMT`, `WITHSTMT`, `NAMESPACE`
- **Declarations:** `VARDECLARE`, `CONSTDECLARE`, `ENUMDECLARE`, `PROCDECLARE`, `FUNCDECLARE`, `TYPEDECLARE`
- **Flow Control:** `IFSTMT`, `IFDEFSTMT`, `SWITCHSTMT`, `BREAKSTMT`, `CONTINUESTMT`, `RETRYSTMT`, `EXITSTMT`, `FALLTHRUSTMT`, `FORSTMT`, `WHILESTMT`, `LOOPSTMT`, `GOTOSTMT`, `RETURN`, `CALL`
- **Sequences:** `SLICE`

## Top-Level Directives

### `include` and `namespace`

See [Top-Level Statements](top_level.md#include-statement) and [Namespaces](declarations.md#namespaces).

```text
INCLUDESTMT ::= ['public'] 'include' FILEREF ['as' NAMESPACEID] EOL
FILEREF     ::= file path (optionally double-quoted)
NAMESPACEID ::= IDENTIFIER

NAMESPACE   ::= 'namespace' IDENTIFIER EOL
```

Only `as <id>` or a comment may follow `FILEREF` on the same line.

### `with` / `without`

See [Top-Level Statements](top_level.md#with--without-directives).

```text
WITHSTMT    ::= ('with' | 'without') WITHOPTION
WITHOPTION  ::= 'profile' | 'profile_time' | 'trace' | 'batch'
              | 'type_check' | 'indirect_includes' | 'inline' [NUMEXPR]
              | 'define' IDENTIFIER
              | 'warning' [WARNOPT]
WARNOPT     ::= SETWARN | ADDWARN | 'save' | 'restore' | 'strict'
SETWARN     ::= ['='] '{' WARNLIST '}'
ADDWARN     ::= ('+=' | '&=') '{' WARNLIST '}'
```

## Expressions & Slicing

See [Slicing](objects.md#slicing).

```text
SLICE ::= '[' INTEXPRESSION '..' INTEXPRESSION ']'
```

## Branching

See [Branching Statements](branching.md).

```text
IFSTMT    ::= 'if' ATOMEXPR [LABEL] 'then' STMTBLK
              { 'elsif' ATOMEXPR 'then' STMTBLK }
              [ 'else' STMTBLK ]
              'end' 'if'

IFDEFSTMT ::= 'ifdef' DEFEXPR 'then' STMTBLK
              { 'elsifdef' DEFEXPR 'then' STMTBLK }
              [ 'elsedef' STMTBLK ]
              'end' 'ifdef'
DEFEXPR   ::= DEFTERM { ('and' | 'or') DEFTERM }
DEFTERM   ::= ['not'] IDENTIFIER

SWITCHSTMT ::= 'switch' EXPRESSION [WITHFALL] [LABEL] 'do'
               { 'case' CASELIST 'then' STMTBLK }
               [ 'case' 'else' STMTBLK ]
               'end' 'switch'
WITHFALL   ::= ('with' | 'without') 'fallthru'
CASELIST   ::= EXPRESSION { ',' EXPRESSION }
```

## Loops and Flow Control

See [Loop Statements](loops.md) and [Flow Control Statements](flow_control.md).

```text
FORSTMT      ::= 'for' IDENTIFIER '=' NUMEXPR 'to' NUMEXPR ['by' NUMEXPR] [LABEL] 'do'
                 STMTBLK
                 'end' 'for'

WHILESTMT    ::= 'while' BOOLEXPR ['with' 'entry'] [LABEL] 'do'
                 STMTBLK ['entry' STMTBLK]
                 'end' 'while'

LOOPSTMT     ::= 'loop' ['with' 'entry'] [LABEL] 'do'
                 STMTBLK ['entry' STMTBLK]
                 'until' BOOLEXPR
                 'end' 'loop'

BREAKSTMT    ::= 'break' [STRINGLIT | NUMEXPR]
CONTINUESTMT ::= 'continue' [STRINGLIT | NUMEXPR]
RETRYSTMT    ::= 'retry' [STRINGLIT | NUMEXPR]
EXITSTMT     ::= 'exit' [STRINGLIT | NUMEXPR]
FALLTHRUSTMT ::= 'fallthru'
GOTOSTMT     ::= 'goto' STRINGLIT
LABELSTMT    ::= 'label' STRINGLIT
```

## Declarations & Calls

See [Declarations & Scope](declarations.md).

```text
VARDECLARE   ::= [SCOPETYPE] DATATYPE IDENTLIST
CONSTDECLARE ::= [SCOPETYPE] 'constant' IDENTLIST
IDENTLIST    ::= IDENT { ',' IDENT }
IDENT        ::= IDENTIFIER ['=' EXPRESSION]

ENUMDECLARE  ::= [SCOPETYPE] (ENUMVAL | ENUMTYPE)
ENUMVAL      ::= 'enum' ['by' ENUMDELTA] IDENTLIST
ENUMTYPE     ::= 'enum' 'type' ['by' ENUMDELTA] IDENTLIST 'end' 'type'
ENUMDELTA    ::= ['+' | '-' | '*' | '/'] NUMEXPR

CALL         ::= [NAMESPACEID ':'] IDENTIFIER '(' [ARGLIST] ')'
ARGLIST      ::= ARGUMENT { ',' ARGUMENT }
ARGUMENT     ::= EXPRESSION | '?'

PROCDECLARE  ::= [SCOPETYPE] 'procedure' IDENTIFIER '(' [PARMLIST] ')' STMTBLK 'end' 'procedure'
FUNCDECLARE  ::= [SCOPETYPE] 'function'  IDENTIFIER '(' [PARMLIST] ')' STMTBLK 'end' 'function'
TYPEDECLARE  ::= [SCOPETYPE] 'type'      IDENTIFIER '(' PARAMETER  ')' STMTBLK 'end' 'type'
PARMLIST     ::= PARAMETER { ',' PARAMETER }
PARAMETER    ::= DATATYPE IDENTIFIER ['=' EXPRESSION]
RETURN       ::= 'return' EXPRESSION
```

Notes:

- A `procedure` body must **not** contain `return` with a value (it may not return an expression).
- A `function` or `type` body must return an expression (`type` returns non-zero for valid, `0` for invalid).
- Calling a function as a standalone statement discards its return value directly.
