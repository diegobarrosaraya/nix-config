# Flattens third-party skill repos into $out/<name>/SKILL.md, the layout ai-skills expects.
# Pocock's repo nests skills by category, and only some of them suit this setup:
# the engineering ones need his issue-tracker setup and overlap superpowers/ponytail.
{ runCommand, inputs }:

let
  pocock = [
    "productivity/grilling"
    "productivity/wait-what"
    "productivity/writing-for-agents"
    "productivity/teach"
    "productivity/to-questionnaire"
    "engineering/wizard"
  ];
in
runCommand "extra-skills" { } ''
  mkdir -p $out/humanizer
  cp -r ${inputs.i-have-adhd}/.cursor/skills/i-have-adhd $out/
  cp ${inputs.humanizer}/SKILL.md $out/humanizer/
  for s in ${toString pocock}; do
    cp -r ${inputs.pocock-skills}/skills/$s $out/
  done
  chmod -R u+w $out
''
