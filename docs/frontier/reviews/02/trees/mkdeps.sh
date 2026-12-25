. $(dirname $0)/deps.sh
dep verne/limits
dep rattle/facts
dep rattle/show
dep math/nat facts show
dep util/unicode
dep util/utf8
dep util/normalize utf8
dep verne/lexer facts show unicode utf8
dep verne/syntax facts lexer nat unicode utf8
dep verne/ast limits facts lexer nat normalize syntax
dep verne/base facts nat show
dep verne/types base lexer facts
dep verne/dispatch facts types
dep verne/ir base facts show
