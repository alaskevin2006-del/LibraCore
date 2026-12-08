import QtQuick
import LibraCore.Network 1.0

// One operation at a time. Only its matching response may update this component.
Item {
    id: root
    visible: false
    property string requestId: ""
    readonly property bool busy: requestId !== ""
    property string error: ""
    signal succeeded(var data, var meta)
    signal failed(var result)
    function send(method, path, query = {}, body = null, authenticated = true) {
        if (busy)
            return false;
        error = "";
        requestId = ApiClient.request(method, path, query, body, authenticated);
        return true;
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (id !== root.requestId)
                return;
            root.requestId = "";
            if (result.ok) {
                root.succeeded(result.body ? result.body.data : null, result.body ? result.body.meta : null);
            } else {
                root.error = result.body && result.body.detail ? result.body.detail : result.message;
                root.failed(result);
            }
        }
    }
}
