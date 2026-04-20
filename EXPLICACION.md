# Explicación completa del compilador

## ¿Qué es un compilador?

Un compilador es un programa que **traduce código fuente** (texto escrito por un humano) a otro lenguaje (generalmente código máquina o código intermedio). Funciona en etapas, donde la salida de cada etapa alimenta a la siguiente.

Este proyecto implementa las **primeras dos etapas** de un compilador:

```
Código fuente (.txt)
        │
        ▼
┌─────────────────┐
│  1. ANÁLISIS    │  ← Lexer (JFlex)
│    LÉXICO       │    Convierte caracteres en tokens
└────────┬────────┘
         │  stream de tokens
         ▼
┌─────────────────┐
│  2. ANÁLISIS    │  ← Parser (CUP)
│   SINTÁCTICO    │    Verifica que los tokens formen frases válidas
└────────┬────────┘
         │  árbol sintáctico + acciones semánticas
         ▼
┌─────────────────┐
│  TABLA DE       │  ← SymbolTable
│   SÍMBOLOS      │    Almacena variables y constantes
└─────────────────┘
```

---

## Herramientas utilizadas

| Herramienta | Qué hace | Archivo |
|-------------|----------|---------|
| **JFlex** | Genera el lexer automáticamente | `lexer.flex` |
| **CUP** | Genera el parser automáticamente | `parser.cup` |
| **Maven** | Coordina la compilación del proyecto | `pom.xml` |
| **Java 18** | Lenguaje de implementación | — |

Tanto JFlex como CUP reciben una **especificación** (los archivos `.flex` y `.cup`) y generan código Java. Nunca tocamos `Lexer.java` ni `parser.java` directamente — esos archivos son generados automáticamente.

---

## Etapa 1: Análisis Léxico (el Lexer)

### ¿Qué hace el Lexer?

El lexer lee el código fuente **carácter por carácter** y lo agrupa en unidades con significado llamadas **tokens**. Es como separar un texto en palabras.

Por ejemplo, si el código fuente es:

```
x := 1 + 2
```

El lexer produce la siguiente secuencia de tokens:

```
IDENTIFIER("x")   ASSIG   INTEGER_CONSTANT("1")   PLUS   INTEGER_CONSTANT("2")
```

### Archivo: `lexer.flex`

El archivo tiene tres secciones separadas por `%%`:

```
[Sección 1: configuración y macros]
%%
[Sección 2: reglas]
```

---

### Macros: definir patrones con nombre

Las macros son **nombres para expresiones regulares** (patrones). Se definen antes del primer `%%` y se usan entre llaves `{}` en las reglas.

```flex
Digit  = [0-9]           ← un dígito cualquiera
Letter = [a-zA-Z]        ← una letra cualquiera (mayúscula o minúscula)
```

Luego se combinan:

```flex
Identifier      = {Letter} ({Letter}|{Digit})*
IntegerConstant = {Digit}+
FloatConstant   = {Digit}+ "." {Digit}* | "." {Digit}+
```

**Cómo leer estos patrones:**
- `{Letter}` = una letra
- `({Letter}|{Digit})*` = cero o más letras o dígitos
- `+` = uno o más
- `*` = cero o más
- `|` = "o" (alternativa)

Entonces `Identifier` matchea cosas como `x`, `nombreVariable`, `var123`.

---

### Palabras reservadas (keywords)

Las palabras reservadas son palabras que el lenguaje "se reserva" para sí mismo y el usuario **no puede usarlas como nombres de variables**.

```flex
Init      = "init"
FloatType = "Float"
IntType   = "Int"
StringType= "String"
If        = "if"
Else      = "else"
While     = "while" | "WHILE"
Read      = "read"
Write     = "write"
And       = "AND"
Or        = "OR"
Not       = "NOT"
In        = "IN"
Do        = "DO"
EndWhile  = "ENDWHILE"
Mod       = "MOD"
DivInt    = "DIV"
```

Nótese que algunas son en minúsculas (`if`, `while`) y otras en mayúsculas (`AND`, `OR`, `DO`, `ENDWHILE`). Esto es una convención de diseño del lenguaje.

---

### ¿Por qué el orden de las reglas importa?

En JFlex, cuando dos reglas pueden matchear el mismo texto, gana:
1. **La regla que produce el token más largo** (regla del "longest match")
2. Si empatan en largo, **la que está primero** en el archivo

Esto es crítico para evitar que `ENDWHILE` se lea como el identificador `ENDWHILE` en lugar del keyword.

Ejemplo concreto:

```
Texto: "ENDWHILE"

Regla {Identifier} matchea: "ENDWHILE" (8 caracteres)
Regla {EndWhile}  matchea: "ENDWHILE" (8 caracteres)
→ Empatan en largo → gana la que está PRIMERO
```

Por eso en el archivo ponemos las **keywords ANTES que `{Identifier}`**:

```flex
{EndWhile}   { return symbol(ParserSym.ENDWHILE); }  ← primero
{Identifier} { return symbol(ParserSym.IDENTIFIER, yytext()); }  ← después
```

Si fuera al revés, `ENDWHILE` sería tratado como un identificador y el parser no lo reconocería como keyword.

---

### Operadores de comparación: dobles antes que simples

```flex
AssignOp = ":=" | "="   ← ":=" antes que "=" solo
Eq = "=="
Le = "<="
Ge = ">="
Ne = "!="
Lt = "<"                 ← estos van DESPUÉS
Gt = ">"
```

Si pusiéramos `<` antes que `<=`, al leer `<=` el lexer tomaría solo el `<` y dejaría el `=` solo. Con `<=` primero, el longest match toma ambos caracteres juntos.

Lo mismo con `:=` vs `=`: ponemos `":=" | "="` en una sola regla `AssignOp`. JFlex aplica longest match: si ve `:=` toma los dos caracteres; si solo ve `=`, toma uno.

---

### Constantes: Float antes que Integer

```flex
FloatConstant   = {Digit}+ "." {Digit}* | "." {Digit}+
IntegerConstant = {Digit}+
```

La regla de `FloatConstant` va **antes** que `IntegerConstant` en las reglas. ¿Por qué? Porque `3.14` empieza con dígitos igual que `314`, y si pusiéramos `{IntegerConstant}` primero, el lexer tomaría `3` como entero y luego `.14` causaría error. Con Float primero, toma `3.14` completo gracias al longest match.

---

### Validaciones en el Lexer

El lexer no solo reconoce tokens — también **valida restricciones del lenguaje**:

#### 1. Longitud de identificadores (máximo 30 caracteres)

```java
{Identifier} {
    if (yytext().length() > MAX_LENGTH)
        throw new InvalidLengthException(yytext());
    return symbol(ParserSym.IDENTIFIER, yytext());
}
```

`MAX_LENGTH = 30` está definido en `Constants.java`. Si alguien escribe `unaVariableConUnNombreDemaisadoLargoQueExcedeLosLimites`, el lexer lanza una excepción y el compilador se detiene con error.

#### 2. Rango de enteros (16 bits: -32768 a 32767)

```java
{IntegerConstant} {
    long val = Long.parseLong(yytext());
    if (val > Short.MAX_VALUE)           // Short.MAX_VALUE = 32767
        throw new InvalidIntegerException(yytext());
    return symbol(ParserSym.INTEGER_CONSTANT, yytext());
}
```

El enunciado especifica que los enteros son de **16 bits** (como `short` en Java). El rango de un short es de -32768 a 32767. Si alguien escribe `99999`, el lexer lo rechaza. Nota: los negativos los maneja el parser (el `-` es un operador separado).

#### 3. Longitud de strings (máximo 50 caracteres)

```java
{StringConstant} {
    String val = yytext();
    if (val.length() - 2 > 50)          // -2 porque incluye las comillas
        throw new InvalidLengthException(val);
    return symbol(ParserSym.STRING_CONSTANT, val);
}
```

La regla del enunciado es que los strings no pueden superar los 50 caracteres. Restamos 2 porque `yytext()` incluye las comillas de apertura y cierre.

#### 4. Strings con distintos tipos de comillas

```flex
StringConstant = \"[^\"\r\n]*\" | \u201C[^\u201D\r\n]*\u201D
```

Acepta tanto comillas rectas `"hola"` como comillas tipográficas `"hola"` (las que aparecen al escribir en Word o editores de texto). Esto hace al compilador más robusto.

---

### Estados del Lexer: los comentarios

Los comentarios son texto que el compilador debe **ignorar por completo**. El problema es que dentro de un comentario puede haber cualquier cosa (operadores, identificadores, etc.) y no queremos que se tokenizan.

La solución: **estados**. El lexer puede estar en distintos "modos":

```
Estado YYINITIAL → modo normal (código fuente)
Estado COMMENT   → dentro de un comentario #+ ... +#
Estado COMMENT_C → dentro de un comentario /* ... */
```

#### Comentarios estilo `#+ ... +#`

```flex
"#+"   { yybegin(COMMENT); }    ← al ver "#+" cambia de estado

<COMMENT> {
  "+#"             { yybegin(YYINITIAL); }  ← al ver "+#" vuelve al modo normal
  [^+\r\n]+        { /* ignorar */ }
  "+"              { /* ignorar */ }
  {LineTerminator} { /* ignorar */ }
}
```

Ejemplo:
```
x := 1  #+ esto es un comentario +#  y := 2
```
El lexer ve `x`, `:=`, `1`, luego ve `#+` y entra en modo COMMENT. Todo lo que sigue se ignora hasta ver `+#`, donde vuelve al modo normal y sigue con `y`, `:=`, `2`.

#### Comentarios estilo `/* ... */`

```flex
"/*"   { yybegin(COMMENT_C); }

<COMMENT_C> {
  "*/"             { yybegin(YYINITIAL); }
  [^*\r\n]+        { /* ignorar */ }
  "*"              { /* ignorar */ }
  {LineTerminator} { /* ignorar */ }
}
```

Mismo principio pero con `/*` y `*/`. El lenguaje acepta ambos estilos.

---

## Etapa 2: Análisis Sintáctico (el Parser)

### ¿Qué hace el Parser?

El parser recibe la secuencia de tokens del lexer y verifica que estén **organizados según las reglas del lenguaje** (la gramática). Es como verificar que las palabras formen oraciones gramaticalmente correctas.

Por ejemplo, `x := 1 + 2` es válido, pero `:= x 1 +` no lo es aunque use los mismos tokens.

### LALR(1): el algoritmo del parser

CUP genera un parser **LALR(1)**. Significa:
- **L**: lee de izquierda a derecha
- **A**: construye el árbol de abajo hacia arriba (bottom-up)
- **R**: produce derivaciones más a la derecha
- **(1)**: mira **1 token adelante** para decidir qué hacer

Con solo 1 token de lookahead, el parser puede desambiguar la mayoría de las construcciones del lenguaje.

---

### Archivo: `parser.cup`

El archivo define:
1. Los **terminales** (tokens que vienen del lexer)
2. Los **no terminales** (construcciones sintácticas)
3. Las **producciones** (reglas de la gramática)

---

### Terminales y No Terminales

**Terminal** = token atómico que viene del lexer (no se puede descomponer más):
```cup
terminal ASSIG;        ← el := o =
terminal IDENTIFIER;   ← cualquier nombre de variable
terminal INTEGER_CONSTANT;
terminal WHILE;
// etc.
```

**No terminal** = construcción compuesta, formada por otros terminales y no terminales:
```cup
non terminal program;         ← el programa completo
non terminal stmt_list;       ← una lista de sentencias
non terminal expression;      ← una expresión aritmética
// etc.
```

---

### La Gramática: cómo funciona

Una producción tiene la forma:
```
no_terminal ::= lo_que_puede_ser ;
```

Por ejemplo:
```cup
stmt ::= assignment_stmt;
stmt ::= if_stmt;
stmt ::= while_stmt;
```

Esto dice: "una sentencia (`stmt`) puede ser una asignación, o un if, o un while".

Cuando el parser lee tokens, va reduciendo grupos de tokens a no terminales, hasta llegar al símbolo inicial `program`.

---

### El símbolo inicial: `program`

```cup
start with program;

program ::= init_block stmt_list  {: System.out.println("Program OK"); :};
program ::= init_block            {: System.out.println("Program OK"); :};
program ::= stmt_list             {: System.out.println("Program OK"); :};
program ::= /* vacío */           {: System.out.println("Program OK"); :};
```

Un programa puede tener:
- Un bloque de declaraciones seguido de sentencias
- Solo un bloque de declaraciones
- Solo sentencias
- Estar completamente vacío (programa válido pero sin nada)

---

### ¿Cómo acepta múltiples sentencias?

La clave está en la producción **recursiva** de `stmt_list`:

```cup
stmt_list ::= stmt_list stmt;   ← una lista + una sentencia más
stmt_list ::= stmt;             ← caso base: una sola sentencia
```

Esto es una **recursión a izquierda**. Funciona así:

```
Código: x := 1   y := 2   z := 3

El parser va acumulando:
  stmt                          → "x := 1"
  stmt_list                     → (una sola sentencia)
  stmt_list stmt                → (la lista anterior + "y := 2")
  stmt_list stmt                → (la lista anterior + "z := 3")
```

No hay límite en cuántas sentencias puede tener un programa — la gramática se aplica tantas veces como sea necesario.

---

### El bloque de declaraciones: `init_block`

```cup
init_block ::= INIT OPEN_BRACE decl_list CLOSE_BRACE;
```

Corresponde a la sintaxis:
```
init {
    x, y : Int
    nombre : String
    precio : Float
}
```

La lista de declaraciones también es recursiva:
```cup
decl_list ::= decl_list decl;   ← múltiples declaraciones
decl_list ::= decl;             ← una sola
```

Cada declaración:
```cup
decl ::= id_list COLON type;
```

Ejemplo: `x, y, z : Int`

La lista de identificadores también es recursiva:
```cup
id_list ::= id_list COMMA IDENTIFIER;   ← varios identificadores
id_list ::= IDENTIFIER;                  ← uno solo
```

**Acción semántica** — cuando se reconoce una declaración, se agregan las variables a la tabla de símbolos:
```java
decl ::= id_list:ids COLON type:t {:
    for (Object name : ids) {
        SymbolTable.getInstance().add(new SymbolEntry((String) name, t));
    }
:};
```

---

### Sentencias disponibles

```cup
stmt ::= assignment_stmt;    ← x := 5
stmt ::= if_stmt;            ← if (condición) { ... }
stmt ::= while_stmt;         ← while (condición) { ... }
stmt ::= special_while_stmt; ← WHILE x IN [1,2,3] DO ... ENDWHILE
stmt ::= read_stmt;          ← read(x)
stmt ::= write_stmt;         ← write(x)
```

---

### Sentencia de asignación

```cup
assignment_stmt ::= IDENTIFIER ASSIG expression;
```

Ejemplo: `x := 5 + 3 * 2`

El `ASSIG` acepta tanto `:=` como `=` (ambos generan el mismo token en el lexer).

---

### Sentencia IF

```cup
if_stmt ::= IF OPEN_BRACKET condition CLOSE_BRACKET OPEN_BRACE stmt_list CLOSE_BRACE;
if_stmt ::= IF OPEN_BRACKET condition CLOSE_BRACKET OPEN_BRACE stmt_list CLOSE_BRACE
            ELSE OPEN_BRACE stmt_list CLOSE_BRACE;
```

Sintaxis:
```
if (x == 5) {
    write(x)
}

if (x == 5) {
    write(x)
} else {
    write(y)
}
```

---

### WHILE normal vs WHILE especial: ¿cómo los distingue el parser?

Este es un punto interesante. El lenguaje tiene **dos tipos de while** que empiezan con el mismo keyword:

```
while (x == 5) { ... }           ← while normal
WHILE x IN [1,2,3] DO ... ENDWHILE  ← while especial
```

¿Cómo sabe el parser cuál es cuál con solo 1 token de lookahead? Mirando el **segundo token** después de `WHILE`:

```
WHILE  (   → sabemos que es un while normal
WHILE  x   → sabemos que es un while especial (x es un IDENTIFIER)
```

Con el primer token después de `WHILE`, el parser ya sabe qué producción aplicar. Eso es el **lookahead de 1**: basta con mirar el siguiente token para desambiguar sin errores.

```cup
while_stmt ::= WHILE OPEN_BRACKET condition CLOSE_BRACKET
               OPEN_BRACE stmt_list CLOSE_BRACE;

special_while_stmt ::= WHILE IDENTIFIER IN OPEN_SQUARE_BRACKET
                       expr_list CLOSE_SQUARE_BRACKET
                       DO stmt_list ENDWHILE;
```

El **WHILE especial** es uno de los temas especiales asignados. Permite iterar sobre una lista explícita de valores:
```
WHILE x IN [1, 2, 3, 10, 20]
DO
    write(x)
ENDWHILE
```

---

### Expresiones aritméticas y la precedencia por estratificación

Esta es la parte más importante de entender. El parser debe interpretar correctamente:

```
2 + 3 * 4
```

Como `2 + (3 * 4) = 14` y NO como `(2 + 3) * 4 = 20`.

Sin hacer nada especial, la gramática sería ambigua. La solución clásica es **estratificar** la gramática en niveles:

```
expression  (nivel bajo: + y -)
    │
    └── term  (nivel medio: * / MOD DIV)
            │
            └── factor  (nivel alto: lo más básico)
```

```cup
expression ::= expression PLUS term;    ← a + b
expression ::= expression SUB term;     ← a - b
expression ::= term;                    ← si no hay + ni -, es solo un term

term ::= term MULT factor;              ← a * b
term ::= term DIV factor;               ← a / b
term ::= term MOD factor;               ← a MOD b (resto)
term ::= term DIV_INT factor;           ← a DIV b (división entera)
term ::= factor;                        ← si no hay * ni /, es solo un factor

factor ::= IDENTIFIER;                  ← una variable: x
factor ::= INTEGER_CONSTANT;            ← un entero: 42
factor ::= FLOAT_CONSTANT;             ← un float: 3.14
factor ::= STRING_CONSTANT;            ← un string: "hola"
factor ::= OPEN_BRACKET expression CLOSE_BRACKET;  ← expresión entre paréntesis
factor ::= SUB factor;                  ← número negativo: -5
```

**¿Por qué esto resuelve la precedencia?**

Cuando el parser ve `2 + 3 * 4`, intenta reducir de abajo hacia arriba:
1. `4` → `factor` → `term`
2. `3 * 4` → `term` (porque `term ::= term MULT factor`)
3. `2` → `factor` → `term`
4. `2 + (3 * 4)` → `expression` (porque `expression ::= expression PLUS term`)

El `*` se "come" primero porque vive en un nivel más bajo (`term`) antes de que el `+` pueda actuar (que vive en `expression`). La estructura jerárquica de la gramática impone la precedencia matemática.

#### MOD y DIV: los temas especiales

`MOD` es el operador de módulo (resto de la división entera). `DIV` es la división entera. Ambos tienen la misma precedencia que `*` y `/`, por eso están en `term`:

```cup
term ::= term MOD factor;      ← 10 MOD 3 = 1
term ::= term DIV_INT factor;  ← 10 DIV 3 = 3
```

---

### Condiciones lógicas: también estratificadas

Las condiciones también tienen precedencia: `NOT` > `AND` > `OR`.

La gramática usa la misma técnica de estratificación:

```cup
condition ::= condition OR cond_and;   ← OR es el de menor precedencia
condition ::= cond_and;

cond_and ::= cond_and AND cond_not;    ← AND tiene más precedencia que OR
cond_and ::= cond_not;

cond_not ::= NOT cond_not;             ← NOT tiene la mayor precedencia
cond_not ::= cond_atom;

cond_atom ::= simple_condition;        ← una comparación simple
cond_atom ::= OPEN_BRACKET condition CLOSE_BRACKET;  ← condición entre paréntesis

simple_condition ::= expression rel_op expression;   ← x == 5, y > 3, etc.

rel_op ::= EQ;    ← ==
rel_op ::= LT;    ← <
rel_op ::= GT;    ← >
rel_op ::= LE;    ← <=
rel_op ::= GE;    ← >=
rel_op ::= NE;    ← !=
```

Ejemplo: `x == 1 OR y > 2 AND NOT z != 3`

Se lee como: `x == 1 OR (y > 2 AND (NOT (z != 3)))`

Porque `NOT` se aplica primero (nivel más bajo en la jerarquía), luego `AND`, luego `OR`.

---

## La Tabla de Símbolos

### ¿Qué es?

La tabla de símbolos es una **estructura de datos** que el compilador mantiene para recordar todas las variables y constantes del programa: su nombre, tipo, valor (si se conoce) y longitud.

Es como un registro de todo lo que "existe" en el programa.

### Estructura de clases

#### `SymbolType` (enum)

```java
public enum SymbolType {
    INT,
    FLOAT,
    STRING
}
```

Solo tres tipos posibles en este lenguaje.

#### `SymbolEntry` (una fila de la tabla)

```java
public class SymbolEntry {
    private final String name;      // nombre: "x", "1", "hola"
    private final SymbolType type;  // tipo: INT, FLOAT, STRING
    private String value;           // valor: "5", "3.14", "texto"
    private int length;             // longitud del nombre o valor
}
```

#### `SymbolTable` (la tabla completa)

```java
public class SymbolTable {
    private static final SymbolTable INSTANCE = new SymbolTable();   // singleton
    private final Map<String, SymbolEntry> entries = new LinkedHashMap<>();
}
```

Usa el patrón **Singleton**: existe una sola tabla en todo el programa (siempre la misma instancia). Se accede con `SymbolTable.getInstance()`.

Usa `LinkedHashMap` para mantener el **orden de inserción** (las entradas aparecen en el orden en que se agregaron).

### ¿Cuándo se agregan entradas?

**Caso 1: Declaraciones en el bloque `init`**

Cuando el parser reconoce `x, y : Int`, la acción semántica agrega `x` e `y` a la tabla:

```java
decl ::= id_list:ids COLON type:t {:
    for (Object name : ids) {
        SymbolTable.getInstance().add(new SymbolEntry((String) name, t));
    }
:};
```

Estas entradas tienen **nombre** y **tipo**, pero no tienen valor aún (el valor se asigna en tiempo de ejecución).

**Caso 2: Constantes literales en expresiones**

Cuando el parser reconoce un número o string literal, lo agrega a la tabla si no existe ya:

```java
factor ::= INTEGER_CONSTANT:c {:
    String val = (String) c;
    if (!SymbolTable.getInstance().contains(val)) {
        SymbolEntry entry = new SymbolEntry(val, SymbolType.INT);
        entry.setValue(val);                  // el valor es el mismo texto
        SymbolTable.getInstance().add(entry);
    }
:};
```

Por ejemplo, si el código tiene `x := 42`, el `42` queda guardado como constante en la tabla.

### Salida: `symbol-table.txt`

Después de compilar exitosamente, se genera el archivo `symbol-table.txt` con formato tabular:

```
NAME                 TYPE       VALUE                LENGTH
-----------------------------------------------------------------
x                    INT        -                    1
y                    FLOAT      -                    1
1                    INT        1                    1
2                    INT        2                    1
3                    INT        3                    1
```

El generador usa `SymbolTableGenerator.java`:

```java
public void generate(FileWriter fileWriter) throws IOException {
    fileWriter.write(String.format("%-20s %-10s %-20s %s%n",
            "NAME", "TYPE", "VALUE", "LENGTH"));
    fileWriter.write("-".repeat(65) + System.lineSeparator());
    for (SymbolEntry entry : SymbolTable.getInstance().getAll()) {
        fileWriter.write(entry.toString() + System.lineSeparator());
    }
}
```

---

## El flujo completo: un ejemplo paso a paso

Tomemos el programa de prueba actual:

```
x := 1
WHILE x IN [1,2,3]
DO
    write(x)
ENDWHILE
```

### Paso 1: El Lexer tokeniza

```
x          → IDENTIFIER("x")
:=         → ASSIG
1          → INTEGER_CONSTANT("1")
WHILE      → WHILE              ← "WHILE" matchea la regla While = "while" | "WHILE"
x          → IDENTIFIER("x")
IN         → IN
[          → OPEN_SQUARE_BRACKET
1          → INTEGER_CONSTANT("1")
,          → COMMA
2          → INTEGER_CONSTANT("2")
,          → COMMA
3          → INTEGER_CONSTANT("3")
]          → CLOSE_SQUARE_BRACKET
DO         → DO
write      → WRITE
(          → OPEN_BRACKET
x          → IDENTIFIER("x")
)          → CLOSE_BRACKET
ENDWHILE   → ENDWHILE
```

### Paso 2: El Parser analiza la estructura

El parser recibe esos tokens y los reduce de abajo hacia arriba:

1. `IDENTIFIER("x")` + `ASSIG` + `INTEGER_CONSTANT("1")` → `assignment_stmt`
2. `WHILE` + `IDENTIFIER("x")` → el lookahead `IN` confirma que es `special_while_stmt`
3. `1`, `2`, `3` se reducen a `factor` → `term` → `expression` → `expr_list`
4. `write(x)` → `write_stmt` → `stmt` → `stmt_list`
5. Todo el WHILE → `special_while_stmt` → `stmt`
6. `assignment_stmt` + `special_while_stmt` → `stmt_list`
7. `stmt_list` → `program`
8. Se imprime "Program OK"

### Paso 3: La Tabla de Símbolos se llena

Durante el parseo, las acciones semánticas agregan:
- `1` → constante INT (aparece 4 veces en el código pero se guarda una sola vez)
- `2` → constante INT
- `3` → constante INT

Las variables declaradas en `init` también se agregarían si hubiera bloque `init`.

---

## Errores que detecta el compilador

| Error | Dónde se detecta | Ejemplo |
|-------|-----------------|---------|
| Identificador muy largo (>30 chars) | Lexer | `unaVariableMuyMuyMuyLargaQueNoSePuede` |
| Entero fuera de rango (>32767) | Lexer | `99999` |
| String muy largo (>50 chars) | Lexer | `"un string con más de cincuenta caracteres en total aquí"` |
| Carácter desconocido | Lexer | `@`, `$` (no son parte del lenguaje) |
| Error sintáctico | Parser | `x 1 :=` (orden incorrecto) |

---

## Resumen de los temas especiales del grupo

### Tema 1: Ciclo Especial (`WHILE x IN [...] DO ... ENDWHILE`)

Sintaxis:
```
WHILE variable IN [valor1, valor2, ..., valorN]
DO
    sentencias
ENDWHILE
```

Regla en el parser:
```cup
special_while_stmt ::= WHILE IDENTIFIER IN OPEN_SQUARE_BRACKET
                       expr_list CLOSE_SQUARE_BRACKET
                       DO stmt_list ENDWHILE;
```

La lista de valores (`expr_list`) puede ser cualquier expresión, no solo constantes.

### Tema 2: MOD y DIV (División entera y módulo)

```
a MOD b   → resto de dividir a entre b  (ej: 10 MOD 3 = 1)
a DIV b   → parte entera de a/b         (ej: 10 DIV 3 = 3)
```

Reglas en el parser (dentro de `term`, misma precedencia que `*` y `/`):
```cup
term ::= term MOD factor;
term ::= term DIV_INT factor;
```

Tokens en el lexer:
```flex
Mod    = "MOD"
DivInt = "DIV"
```

---

## Diagrama de la gramática completa

```
program
├── init_block
│   └── INIT { decl_list }
│       └── decl_list
│           └── id_list : type
│               ├── id_list → IDENTIFIER, IDENTIFIER, ...
│               └── type → Int | Float | String
└── stmt_list
    └── stmt (repetido N veces)
        ├── assignment_stmt    → IDENTIFIER := expression
        ├── if_stmt            → if (condition) { stmt_list } [else { stmt_list }]
        ├── while_stmt         → while (condition) { stmt_list }
        ├── special_while_stmt → WHILE IDENTIFIER IN [expr_list] DO stmt_list ENDWHILE
        ├── read_stmt          → read(IDENTIFIER)
        └── write_stmt         → write(expression)
```

```
expression
└── term (+ | -)
    └── factor (* | / | MOD | DIV)
        ├── IDENTIFIER
        ├── INTEGER_CONSTANT
        ├── FLOAT_CONSTANT
        ├── STRING_CONSTANT
        ├── (expression)
        └── - factor

condition
└── cond_and (OR)
    └── cond_not (AND)
        └── cond_atom (NOT)
            ├── simple_condition → expression rel_op expression
            └── (condition)
```