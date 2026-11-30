module String_map = Map.Make (String)

type t = Ast.response String_map.t

let empty = String_map.empty

let record ~name response store =
  if name = "" then store else String_map.add name response store

let lower = String.lowercase_ascii

(* A reference like "login.response.body.data.id" splits into
   name="login", kind="body", rest="data.id". *)
let split_reference ref =
  match String.split_on_char '.' ref with
  | name :: "response" :: kind :: rest -> Some (name, kind, String.concat "." rest)
  | _ -> None

(* Response bodies are untrusted: never let a parse failure escape. *)
let parse_json body = try Some (Yojson.Safe.from_string body) with _ -> None

let body_value response path =
  let steps = Json_path.parse path in
  match parse_json response.Ast.body with
  | Some json -> Json_path.lookup json steps
  | None ->
      (* A non-JSON body (e.g. a bare token) is usable whole: an empty path
         yields the raw body, trimmed. An empty body resolves to nothing. *)
      let raw = String.trim response.Ast.body in
      if steps = [] && raw <> "" then Some raw else None

let header_value response header =
  let header = lower header in
  List.find_map
    (fun (name, data) -> if lower name = header then Some data else None)
    response.Ast.headers

let source store ref =
  match split_reference ref with
  | Some (name, "body", path) -> (
      match String_map.find_opt name store with
      | Some response -> body_value response path
      | None -> None)
  | Some (name, "headers", header) -> (
      match String_map.find_opt name store with
      | Some response -> header_value response header
      | None -> None)
  | _ -> None

(* --- Explaining why a reference did not resolve ------------------------- *)

let max_listed = 10

let list_names names =
  let count = List.length names in
  let shown = List.filteri (fun i _ -> i < max_listed) names in
  let shown = String.concat ", " shown in
  if count > max_listed then Printf.sprintf "%s, … (%d more)" shown (count - max_listed)
  else shown

let kind_of = function
  | `Assoc _ -> "an object"
  | `List _ -> "an array"
  | _ -> "a scalar"

let contents = function
  | `Assoc [] -> "it has no keys"
  | `Assoc fields -> "keys: " ^ list_names (List.map fst fields)
  | `List items -> Printf.sprintf "length %d" (List.length items)
  | _ -> "no keys"

let extend prefix = function
  | Json_path.Field key -> if prefix = "" then key else prefix ^ "." ^ key
  | Json_path.Index i -> Printf.sprintf "%s[%d]" prefix i

let where prefix = if prefix = "" then "the top level" else "`" ^ prefix ^ "`"

(* Walk the path like [Json_path.lookup], but on failure say where and why. *)
let rec explain_path name prefix json steps =
  let body = Printf.sprintf "the %S response body" name in
  match steps, json with
  | [], (`Assoc _ | `List _) ->
      Some
        (Printf.sprintf "%s of %s is %s, not a single value (%s)" (where prefix) body
           (kind_of json) (contents json))
  | [], _ -> None
  | (Json_path.Field key as step) :: rest, `Assoc fields -> (
      match List.assoc_opt key fields with
      | Some next -> explain_path name (extend prefix step) next rest
      | None ->
          Some
            (Printf.sprintf "no key %S at %s of %s (%s)" key (where prefix) body
               (contents json)))
  | (Json_path.Index i as step) :: rest, `List items -> (
      match if i < 0 then None else List.nth_opt items i with
      | Some next -> explain_path name (extend prefix step) next rest
      | None ->
          Some
            (Printf.sprintf "index %d is out of range at %s of %s (%s)" i (where prefix)
               body (contents json)))
  | Json_path.Field key :: _, _ ->
      Some
        (Printf.sprintf "cannot take key %S: %s of %s is %s" key (where prefix) body
           (kind_of json))
  | Json_path.Index i :: _, _ ->
      Some
        (Printf.sprintf "cannot take index %d: %s of %s is %s" i (where prefix) body
           (kind_of json))

let explain_body name response path =
  let steps = Json_path.parse path in
  match parse_json response.Ast.body with
  | Some json -> explain_path name "" json steps
  | None when String.trim response.Ast.body = "" ->
      Some (Printf.sprintf "the %S response body is empty" name)
  | None ->
      Some
        (Printf.sprintf
           "the %S response body is not JSON, so it has no path `%s`; use \
            {{%s.response.body}} for the whole body"
           name path name)

let explain_header name response header =
  let available = list_names (List.map fst response.Ast.headers) in
  let available = if available = "" then "it has no headers" else "headers: " ^ available in
  if header = "" then
    Some
      (Printf.sprintf "name a header, e.g. {{%s.response.headers.Content-Type}} (%s)"
         name available)
  else Some (Printf.sprintf "no header %S in the %S response (%s)" header name available)

let explain store ref =
  match split_reference ref with
  | None -> None
  | Some _ when source store ref <> None -> None
  | Some (name, kind, rest) -> (
      match String_map.find_opt name store with
      | None ->
          let stored =
            match String_map.bindings store with
            | [] -> "no responses are stored yet"
            | bindings -> "stored: " ^ list_names (List.map fst bindings)
          in
          Some
            (Printf.sprintf
               "no stored response named %S — run the `# @name %s` request first; \
                responses are kept only until :FreightRestart (%s)"
               name name stored)
      | Some response -> (
          match kind with
          | "body" -> explain_body name response rest
          | "headers" -> explain_header name response rest
          | other ->
              Some
                (Printf.sprintf
                   "unknown response field %S; use %s.response.body… or \
                    %s.response.headers.<name>"
                   other name name)))
