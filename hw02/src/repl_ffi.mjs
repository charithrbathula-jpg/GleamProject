// Reading lines from the terminal and flags from the command line, which the
// Gleam standard library can't do on the JavaScript target. Node's readline
// keeps a history, so the up and down arrows recall earlier lines. Used by
// repl.gleam.

import readline from "node:readline";

export function hasFlag(flag) {
  return process.argv.includes(flag);
}

export function start(prompt, respond) {
  const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout,
    prompt,
  });
  rl.on("line", (line) => {
    const text = line.trim();
    if (text === "exit" || text === "quit") return rl.close();
    if (text !== "") console.log(respond(text));
    rl.prompt();
  });
  // Ctrl-D, exit, or the end of piped input.
  rl.on("close", () => {
    console.log("");
    process.exit(0);
  });
  rl.prompt();
}
