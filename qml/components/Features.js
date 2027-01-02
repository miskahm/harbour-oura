.pragma library

// Numeric keys match the firmware IDs. Missing and transient modes are read-only.
function editable(value) {
    return value === 0 || value === 1
}

function toggle(modes, draft, id) {
    var next = {}
    for (var key in draft) next[key] = draft[key]
    function value(k) { return next[k] === undefined ? modes[k] : next[k] }
    function set(k, mode) {
        if (modes[k] === mode) delete next[k]
        else next[k] = mode
    }
    if (!editable(modes[id])) return draft
    var wanted = 1 - value(id)
    if (id === 3 && wanted === 1) {
        if (!editable(modes[11])) return draft
        set(11, 1)
    }
    if (id === 11 && wanted === 0) {
        if (!editable(modes[3])) return draft
        set(3, 0)
    }
    set(id, wanted)
    return next
}
