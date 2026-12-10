import QtQuick
import qs.config

QtObject {
    required property var niri
    required property var minimized

    function action(name, args, done) {
        const payload = {};
        payload[name] = args;
        niri.request({ "Action": payload }, done);
    }

    function nameDesk(desk, desks, done) {
        const prefix = I18n.t("Стол ", "Desk ");
        let number = Math.max(1, desk.idx);
        while (desks.some(d => d.name === prefix + number))
            number++;
        action("SetWorkspaceName", { "name": prefix + number, "workspace": { "Id": desk.id } }, done);
    }

    function createDesk(output, windowId) {
        const desks = niri.workspacesOn(output);
        const active = niri.allWorkspaces.find(d => d.output === output && d.is_active);
        const last = desks[desks.length - 1] || active;
        const open = () => {
            const args = { "output": output };
            if (windowId !== undefined)
                args.window = windowId;
            action("OpenSpareWorkspace", args, (reply, err) => {
                if (err)
                    return;
                niri.request("Workspaces", (state, error) => {
                    if (error || !state?.Workspaces)
                        return;
                    const created = state.Workspaces.find(d => d.output === output && d.is_active);
                    if (created && !created.name)
                        nameDesk(created, state.Workspaces);
                });
            });
        };
        // An empty active desk is itself niri's spare desk. Naming it gives the output a new spare.
        if (last?.is_active && !last.name && !niri.windowsOn(last.id).length)
            nameDesk(last, niri.allWorkspaces, (reply, err) => { if (!err) open(); });
        else
            open();
    }

    function closeDesk(output, id) {
        const desks = niri.workspacesOn(output);
        const index = desks.findIndex(d => d.id === id);
        const desk = desks[index];
        const neighbor = desks[index - 1] || desks[index + 1];
        if (!desk || !neighbor)
            return;

        niri.request("Windows", (state, err) => {
            if (err || !state?.Windows)
                return;
            const windows = state.Windows.filter(w => w.workspace_id === id);
            const moveNext = position => {
                if (position === windows.length) {
                    finishCloseDesk(desk, neighbor);
                    return;
                }
                action("MoveWindowToWorkspace", {
                    "window_id": windows[position].id,
                    "reference": { "Id": neighbor.id },
                    "focus": false
                }, (reply, error) => { if (!error) moveNext(position + 1); });
            };
            moveNext(0);
        });
    }

    function finishCloseDesk(desk, neighbor) {
        // Handled means niri processed the action. The window or target may have disappeared.
        niri.request("Windows", (state, err) => {
            if (err || !state?.Windows || state.Windows.some(w => w.workspace_id === desk.id))
                return;
            if (desk.is_active)
                action("FocusWorkspace", { "reference": { "Id": neighbor.id } });
            action("UnsetWorkspaceName", { "reference": { "Id": desk.id } }, (reply, error) => {
                if (error)
                    return;
                // Native minimized windows have no workspace, so update where they return.
                const origin = Object.assign({}, minimized.origin);
                for (const id of Object.keys(origin)) {
                    if (origin[id].ws === desk.id)
                        origin[id] = Object.assign({}, origin[id], { "ws": neighbor.id });
                }
                minimized.origin = origin;
            });
        });
    }
}
