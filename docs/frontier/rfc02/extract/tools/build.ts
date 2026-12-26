// Bazel checks the generated library and both drivers. The evaluator
// is the separate, unproved reference executable.
function run(command:string[]){
  const result=Bun.spawnSync(command,{stdout:"inherit",stderr:"inherit"})
  if(!result.success)throw Error(command.join(" ")+" exited with "+result.exitCode)
}

const pkg="docs/frontier/rfc02/extract"
export function build(){
  run(["bazel","build","//"+pkg,"//"+pkg+"/check","//"+pkg+"/bench:extract_bench",
       "//docs/frontier/rfc02/evaluator:evaluator_unproved"])
}

export function benchmark(){
  run(["bazel-bin/"+pkg+"/bench/extract_bench"])
}
