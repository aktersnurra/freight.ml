type t

val empty : t

val record : name:string -> Ast.response -> t -> t
(** Store [response] under [name]. An empty [name] is ignored (unnamed
    requests cannot be chained). Re-recording a name overwrites it. *)

val source : t -> Resolver.source
(** Resolve [<name>.response.body(.<path>)?] and
    [<name>.response.headers.<header>] references. Body paths use the
    {!Json_path} subset; header lookup is case-insensitive. When the body is
    not valid JSON, an empty path ([<name>.response.body]) yields the raw body,
    trimmed; any other path is [None]. Returns [None] for unknown names, missing
    paths, non-scalar leaves, and empty bodies. *)

val explain : t -> string -> string option
(** [explain store ref] says why [source store ref] is [None], for a
    [<name>.response.…] reference: no stored response (listing the stored
    names), a non-JSON or empty body, a missing JSON key or index (listing the
    keys or length at the point the path failed), a non-scalar leaf, or a
    missing header (listing the headers). Returns [None] when [ref] is not a
    response reference or does resolve. Pure and total. *)
