# Formal Syntax

## Basics

The syntax of Euphoria is described using a form of BNF notation.

{{{
ALPHA ==: ('a' - 'z') | ('A' - 'Z')
DIGIT ==: ('0' - '9')
USCORE ==: '_'
EOL ==: new line character

IDENTIFIER ==: ( ALPHA | USCORE ) [(AlPHA | DIGIT | USCORE) ... ]

EXPRESSION ==: NUMEXPR | STREXPR | SEQEXPR | BOOLEXPR

NUMEXPR ==: (an expression that evaluates to an atom)

STREXPR ==: (an expression that evaluates to a string sequence)

SEQEXPR ==: (an expression that evaluates to an sequence)

BOOLEXPR ==: (an expression that evaluates to an atom in which zero represents
              falsehood and non-zero represents truth)

BINARYEXPR ==: [ EXPRESSION BINOP EXPRESSION ]

BINOP ==: 'and' | 'or' | 'xor' | '+' | '-' | '*' | '/'

UNARYEXPR ==: [ UNARYOP EXPRESSION ]

UNARYOP ==: 'not' | '-'

STATEMENT ==:

STMTBLK ==: STATEMENT [STATEMENT ...]

LABEL       ==:  'label' STRINGLIT

LISTDELIM   ==:  ','

STRINGLIT   ==: SIMPLESTRINGLIT | RAWSTRINGLIT

SIMPLESTRINGLIT ==: SSLITSTART [ (CHAR | ESCCHAR) ... ] SSLITEND
SSLITSTART  ==: '"'
SSLITEND    ==: '"'
CHAR        ==: (any byte value)
ESCCHAR     ==: ESCLEAD ( 't' | 'n' | 'r' | '\' | '"' \ ''')
ESCLEAD     ==: '\'

RAWSTRINGLIT ==: DQRAWSTRING | BQRAWSTRING
DQRAWSTRING ==: '"""' [ MARGINSTR ] [CHAR ...] '"""'
BQRAWSTRING ==: '`' [ MARGINSTR ] [CHAR ...] '`'
MARGINSTR  ==: '_' ...

SCOPETYPE ==: 'global' | 'public' | 'export' | 'override'

DATATYPE ==: 'atom' | 'integer' | 'sequence' | 'object' | IDENTIFER
}}}

## Statements

### Directives

`INCLUDESTMT`\\
`WITHSTMT`\\
`NAMESPACE`\\

### Variables, Constants, Enums
`VARDECLARE`\\
`CONSTDECLARE`\\
`ENUMDECLARE`\\
`SLICING`\\

### Flow Control

`IFSTMT`\\
`SWITCHSTMT`\\
`BREAKSTMT`\\
`CONTINUESTMT`\\
`RETRYSTMT`\\
`EXITSTMT`\\
`FALLTHRUSTMT`\\
`FORSTMT`\\
`WHILESTMT`\\
`LOOPSTMT`\\
`GOTOSTMT`\\
`CALL`\\
`IFDEFSTMT`\\

### Routines

`PROCDECLARE`\\
`FUNCDECLARE`\\
`TYPEDECLARE`\\
`RETURN`\\

### include

{{{
 INCLUDESTMT  ==:  'include' FILEREF [ 'as' NAMESPACEID ] EOL
 FILEREF  ==:  A file path that may be enclosed in double-quotes.
 NAMESPACEID ==: IDENTIFIER
}}}
**NOTE** that after the file reference, the only text allowed is the keyword
'as' or the start of a comment. Nothing else is permitted on the same text line.

    See Also: `include statement`

## Sequence Slice

{{{
SLICE      ==: SLICESTART INTEXPRESSION SLICEDELIM INTEXPRESSION SLICEEND
SLICESTART ==: '['
SLICEDELIM ==: '..'
SLICEEND   ==: ']'
}}}
    See Also: `Slicing of Sequences`

## if

{{{
 IFSTMT  ==:  IFTEST [ ELSIF ...] [ELSE] ENDIF
 IFTEST  ==:  'if' ATOMEXPR [ LABEL ] 'then' [ STMTBLOCK ]
 ELSIF   ==:  'elsif' ATOMEXPR 'then' [ STMTBLOCK ]
 ELSE    ==:  'else' [ STMTBLOCK ]
 ENDIF   ==:  'end' 'if'
}}}
    See Also: `if statement`

## ifdef

{{{
 IFDEFSTMT  ==:  IFDEFTEST [ ELSDEFIF ...] [ELSEDEF] ENDDEFIF
 IFDEFTEST  ==:  'ifdef' DEFEXPR 'then' [ STMTBLOCK ]
 ELSDEFIF   ==:  'elsifdef' DEFEXPR 'then' [ STMTBLOCK ]
 ELSEDEF    ==:  'elsedef' [ STMTBLOCK ]
 ENDDEFIF   ==:  'end' 'ifdef'
 DEFEXPR    ==:  DEFTERM [ DEFOP DEFTERM ]
 DEFTERM    ==:  [ 'not' IDENTIFIER ]
 DEFOP      ==:  'and' | 'or'
}}}
    See Also: `ifdef statement`

### switch

{{{
 SWITCHSTMT  ==:  SWITCHTEST CASE [ CASE ...] [ CASEELSE ] [ ENDSWITCH ]
 SWITCHTEST  ==:  'switch' EXPRESSION [ WITHFALL ] [ LABEL ] 'do'
 WITHFALL    ==:  ('with' | 'without') 'fallthru'
 CASE        ==:  'case' CASELIST 'then' [ STMTBLOCK ]
 CASELIST    ==:  EXPRESSION [(LISTDELIM EXPRESSION) ...]
 CASEELSE    ==:  'case' 'else'
 ENDSWITCH   ==:  'end' 'switch'
}}}
    See Also: `switch statement`

## break

{{{
 BREAKSTMT       ==:  'break' [ STRINGLIT ]
}}}
    See Also: `break statement`

## continue

{{{
 CONTINUESTMT       ==:  'continue' [ STRINGLIT ]
}}}
    See Also: `continue statement`

## retry

{{{
 RETRYSTMT       ==:  'retry' [ STRINGLIT ]
}}}
    See Also: `retry statement`

## exit

{{{
 EXITSTMT       ==:  'exit' [ STRINGLIT ]
}}}
    See Also: `exit statement`

## fallthru

{{{
 FALLTHRUSTMT       ==:  'fallthru'
}}}
    See Also: `switch statement`

## for

{{{
 FORSTMT ==: 'for' FORIDX [ LABEL ] 'do' [STMTBLK] 'end' 'for'
 FORIDX  ==: IDENTIFIER '=' NUMEXPR 'to' NUMEXPR ['by' NUMEXPR]
}}}
    See Also: `for statement`

## while

{{{
WHILESTMT ==:
        'while' BOOLEXPR [WITHENTRY] [LABEL] 'do' STMTBLK [ENTRY] 'end' 'while'
WITHENTRY ==: 'with' 'entry'
ENTRY ==: 'entry' [STMTBLK]
}}}
   See Also: `while statement`

## loop

{{{
LOOPSTMT ==:
   'loop' [WITHENTRY] [LABEL] 'do' STMTBLK [ENTRY] 'until' BOOLEXPR 'end' 'loop'
}}}
   See Also: `loop until statement`

## goto

{{{
 GOTOSMT ==: 'goto' LABEL
}}}
  See Also: `goto statement`

## declare a variable

{{{
VARDECLARE ==: [SCOPETYPE] DATATYPE IDENTLIST
IDENTLIST ==: IDENT [',' IDENTLIST]
IDENT ==: IDENTIFIER [ '=' EXPRESSION ]
}}}
Notes:
- The type of the `EXPRESSION` must be compatable with the `DATATYPE`.

## declare a constant

{{{
CONSTDECLARE ==: [SCOPETYPE] 'constant' IDENTLIST
}}}

## declare an enumerated value

{{{
ENUMDECLARE ==: [SCOPETYPE] [ ENUMVAL | ENUMTYPE ]
ENUMVAL ==: 'enum' ['by' ENUMDELTA ] IDENTLIST
ENUMDELTA ==: [ '+' | '-' | '*' | '/' ] NUMEXPR
ENUMTYPE ==: 'enum' 'type' ['by' ENUMDELTA ] IDENTLIST 'end' 'type'
}}}

## call a procedure or function

Used to call (invoke) either a procedure or a function.
{{{
CALL ==: IDENTIFIER '(' [ARGLIST] ')'
ARGLIST ==: ARGUMENT [',' ARGLIST]
}}}
  See Also: `procedures` `functions`

## declare a procedure

{{{
PROCDECLARE ==: [SCOPETYPE] 'procedure' IDENTIFIER '(' [PARMLIST] ')' [STMTBLK] 'end' 'procedure'
PARMLIST ==: PARAMETER [',' PARMLIST]
PARAMETER ==: DATATYPE IDENTIFER
}}}
Notes:
- The `procedure` statement block **must not** contain a `return` statememt.

  See Also: `procedures`

## declare a function

{{{
FUNCDECLARE ==: [SCOPETYPE] 'function' IDENTIFIER '(' [PARMLIST] ')' [STMTBLK] 'end' 'function'
PARMLIST ==: PARAMETER [',' PARMLIST]
PARAMETER ==: DATATYPE IDENTIFER
}}}
Notes:
- The `function` statement block **must** contain a `return` statememt.

  See Also: `functions`

## declare a user defined type

{{{
TYPEDECLARE ==: [SCOPETYPE] 'type' IDENTIFIER '(' PARAMETER ')' [STMTBLK] 'end' 'type'
PARAMETER ==: DATATYPE IDENTIFER
}}}
Notes:
- The `type` statement block **must** contain a `return` statememt.
- It must return an integer; 0 means that the supplied argument is not of the correct type.

  See Also: `types`

## return the result of a function

{{{
RETURN ==: 'return' EXPRESSION
}}}

  See Also: `types`

## default namespace
{{{
NAMESPACE ==: 'namespace' IDENTIFIER EOL
}}}

  See Also: `Using namespaces`

## with options

{{{
WITHSTMT ==: [ "with" | "without" ] WITHOPTION
WITHOPTION ==: [ "profile" | "profile_time" | "trace" | "batch" |
                 "type_check" | "indirect_includes" | "inline" | WITHWARNING ]
WITHWARNING ==: "warning" [ WARNOPT]
WARNOPT ==: SETWARN | ADDWARN | SAVEWARN | RESTOREWARN | STRICTWARN
SETWARN ==: ['='] '{' WARNLIST '}'
ADDWARN ==: ['+=' | '&='] '{' WARNLIST '}'
SAVEWARN ==: 'save'
RESTOREWARN ==: 'restore'
STRICTWARN ==: 'strict'
}}}

  See Also: `with / without`
