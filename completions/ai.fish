# fish completions for llama-cozy (ai / ailist)

function __ai_models
    command ai list --names 2>/dev/null
end

complete -c ai -f
complete -c ai -n __fish_use_subcommand -a run     -d 'Chat with a model'
complete -c ai -n __fish_use_subcommand -a list    -d 'List local models'
complete -c ai -n __fish_use_subcommand -a serve   -d 'Start OpenAI-compatible server'
complete -c ai -n __fish_use_subcommand -a web     -d 'Chat in the browser (web UI)'
complete -c ai -n __fish_use_subcommand -a pull    -d 'Download a GGUF from Hugging Face (or search by words)'
complete -c ai -n __fish_use_subcommand -a search  -d 'Search GGUF models on Hugging Face'
complete -c ai -n __fish_use_subcommand -a info    -d 'Size, quantization, architecture, vision'
complete -c ai -n '__fish_seen_subcommand_from pull' -l no-vision -d 'Do not download the vision projector'
complete -c ai -n __fish_use_subcommand -a rm      -d 'Delete a model'
complete -c ai -n __fish_use_subcommand -a bench   -d 'Benchmark a model'
complete -c ai -n __fish_use_subcommand -a fit     -d 'What fits on this machine (dry run)'
complete -c ai -n __fish_use_subcommand -a doctor  -d 'Check the setup'
complete -c ai -n __fish_use_subcommand -a setup   -d 'Download the right llama.cpp for this PC'
complete -c ai -n __fish_use_subcommand -a update  -d 'Update llama.cpp'
complete -c ai -n '__fish_seen_subcommand_from setup update' -l backend -x -a 'cuda vulkan rocm cpu' -d 'Force a backend'
complete -c ai -n '__fish_seen_subcommand_from setup update' -l dry-run -d 'Only show the plan'
complete -c ai -n '__fish_seen_subcommand_from setup update' -l force -d 'Reinstall'
complete -c ai -n '__fish_seen_subcommand_from setup update' -l version -x -d 'Specific build, e.g. b12855'
complete -c ai -n __fish_use_subcommand -a config  -d 'Show or change settings'
complete -c ai -n __fish_use_subcommand -a help    -d 'Show help'
complete -c ai -n __fish_use_subcommand -a '(__ai_models)' -d 'Model'

complete -c ai -n '__fish_seen_subcommand_from run chat serve web rm remove bench info fit' -a '(__ai_models)' -d 'Model'
complete -c ai -n '__fish_seen_subcommand_from run chat serve' -s c -l ctx -x -d 'Context size'
complete -c ai -n '__fish_seen_subcommand_from run chat' -s s -l system -x -d 'System prompt'
complete -c ai -n '__fish_seen_subcommand_from run chat' -s p -l prompt -x -d 'One-shot prompt'
complete -c ai -n '__fish_seen_subcommand_from run chat serve web' -l cpu -d 'No GPU offload'
complete -c ai -n '__fish_seen_subcommand_from run chat serve web' -l text-only -d 'Ignore the vision projector (saves VRAM)'
complete -c ai -n '__fish_seen_subcommand_from serve' -l open -d 'Open the web UI in the browser'
complete -c ai -n '__fish_seen_subcommand_from serve' -l port -x -d 'Port'
complete -c ai -n '__fish_seen_subcommand_from serve' -l host -x -d 'Host'
complete -c ai -n '__fish_seen_subcommand_from rm remove' -s y -l yes -d 'No confirmation'

complete -c ai -n '__fish_seen_subcommand_from config; and not __fish_seen_subcommand_from show path edit get set' -a 'show path edit get set'
complete -c ai -n '__fish_seen_subcommand_from get set' -a 'MODELS_DIR SYSTEM_PROMPT CTX GPU_LAYERS FIT_TARGET HOST PORT BIN_DIR EXTRA_ARGS'

complete -c ailist -f -a '--names --paths'
