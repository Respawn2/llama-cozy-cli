# bash completions for llama-cozy (ai / ailist)

_ai_complete() {
    local cur=${COMP_WORDS[COMP_CWORD]}
    local IFS=$'\n'
    local cmds=$'run\nlist\nserve\nweb\npull\nsearch\ninfo\nrm\nbench\nfit\ndoctor\nsetup\nupdate\nconfig\nhelp'
    local models; models=$(command ai list --names 2>/dev/null)

    if [ "$COMP_CWORD" -eq 1 ]; then
        mapfile -t COMPREPLY < <(compgen -W "$cmds"$'\n'"$models" -- "$cur")
        return
    fi
    case ${COMP_WORDS[1]} in
        run|chat|serve|web|rm|remove|bench|info|fit)
            if [[ $cur == -* ]]; then
                mapfile -t COMPREPLY < <(compgen -W $'--ctx\n--system\n--prompt\n--cpu\n--text-only\n--open\n--port\n--host\n--yes' -- "$cur")
            else
                mapfile -t COMPREPLY < <(compgen -W "$models" -- "$cur")
            fi ;;
        setup|update)
            mapfile -t COMPREPLY < <(compgen -W $'--backend\n--dry-run\n--force\n--version' -- "$cur") ;;
        config)
            if [ "$COMP_CWORD" -eq 2 ]; then
                mapfile -t COMPREPLY < <(compgen -W $'show\npath\nedit\nget\nset' -- "$cur")
            else
                mapfile -t COMPREPLY < <(compgen -W $'MODELS_DIR\nSYSTEM_PROMPT\nCTX\nGPU_LAYERS\nFIT_TARGET\nHOST\nPORT\nBIN_DIR\nEXTRA_ARGS' -- "$cur")
            fi ;;
    esac
}
complete -F _ai_complete ai
