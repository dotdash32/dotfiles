;; extends

; Semantic tokens default to priority 125 and treesitter to 100, so stale
; clangd ranges (wrong line after an insert) paint namespaces/types on top of
; comments. Keep comment captures above LSP so // lines stay one color.
((comment) @comment
  (#set! priority 200))
