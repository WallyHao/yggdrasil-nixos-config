values: file:
let
  keys = builtins.attrNames values;
in
builtins.replaceStrings (map (key: "@${key}@") keys) (map (key: values.${key}) keys) (
  builtins.readFile file
)
