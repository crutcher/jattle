// Keep a refusal on one line. TRACE includes the normal forms and checker diagnostic.
try {
  const args = process.argv.slice(2);
  if (["--build", "--all", "--base"].includes(args[0]!)) (await import("./workflow")).workflow(args);
  else await import("./emit");
} catch (error) {
  const message = error instanceof Error ? error.message : String(error);
  console.error(process.env.TRACE ? error : message.replace(/^stops: /, "").replace(/\s+/g, " ").slice(0, 360));
  process.exitCode = 1;
}
