const selectedMigrationFiles = new Map();
window.pipelineMigrationApi = {
    async request(operation, url) {
        try {
            const response = await fetch(url, {
                method: operation.toUpperCase(),
                credentials: "same-origin"
            });
            return JSON.stringify({
                ok: response.ok,
                status: response.status,
                body: await response.text()
            });
        } catch (error) {
            return JSON.stringify({ ok: false, status: 0, body: JSON.stringify({ message: error.message }) });
        }
    },
    async upload(url, antiforgeryUrl, inputId, destinationMappings) {
        try {
            const input = document.getElementById(inputId);
            const selectedFile = input && input.files && input.files[0];
            const file = selectedFile || selectedMigrationFiles.get(inputId);
            if (!file) {
                return JSON.stringify({ ok: false, status: 400, body: JSON.stringify({ message: "Select a migration package first." }) });
            }
            // Keep the browser File reference alive across validation and the later import request.
            if (selectedFile) selectedMigrationFiles.set(inputId, selectedFile);
            const form = new FormData();
            form.append("file", file, file.name);
            if (destinationMappings) form.append("destinationMappings", destinationMappings);

            // ASP.NET Core binds this request token to the antiforgery cookie issued by the GET.
            const tokenResponse = await fetch(antiforgeryUrl, {
                method: "GET",
                credentials: "same-origin",
                headers: { "Accept": "application/json" }
            });
            if (!tokenResponse.ok) {
                throw new Error("Could not prepare the secure migration upload.");
            }
            const tokenPayload = await tokenResponse.json();
            if (!tokenPayload.requestToken) {
                throw new Error("The server did not provide a migration security token.");
            }
            const response = await fetch(url, {
                method: "POST",
                body: form,
                credentials: "same-origin",
                headers: { "RequestVerificationToken": tokenPayload.requestToken }
            });
            return JSON.stringify({
                ok: response.ok,
                status: response.status,
                body: await response.text()
            });
        } catch (error) {
            return JSON.stringify({ ok: false, status: 0, body: JSON.stringify({ message: error.message }) });
        }
    },
    async download(url, antiforgeryUrl, payload) {
        try {
            // Fetch the antiforgery token bound to the user's session cookie.
            const tokenResponse = await fetch(antiforgeryUrl, {
                method: "GET",
                credentials: "same-origin",
                headers: { "Accept": "application/json" }
            });
            if (!tokenResponse.ok) {
                return JSON.stringify({ ok: false, status: 0, body: JSON.stringify({ message: "Could not prepare the secure migration download." }) });
            }
            const tokenPayload = await tokenResponse.json();
            if (!tokenPayload.requestToken) {
                return JSON.stringify({ ok: false, status: 0, body: JSON.stringify({ message: "The server did not provide a migration security token." }) });
            }

            // POST the export request with the antiforgery token so it cannot be triggered cross-site.
            const response = await fetch(url, {
                method: "POST",
                credentials: "same-origin",
                headers: {
                    "Content-Type": "application/json",
                    "RequestVerificationToken": tokenPayload.requestToken
                },
                body: JSON.stringify(payload || {})
            });

            if (!response.ok) {
                // Surface server-supplied error messages for failed exports.
                let message = "Pipeline export failed.";
                try {
                    const errorBody = await response.json();
                    if (errorBody && typeof errorBody.message === "string" && errorBody.message) {
                        message = errorBody.message;
                    }
                } catch (_) {
                    try { message = (await response.text()) || message; } catch (_) { /* keep fallback */ }
                }
                return JSON.stringify({ ok: false, status: response.status, body: JSON.stringify({ message: message }) });
            }

            const contentDisposition = response.headers.get("Content-Disposition") || "";
            const filenameMatch = contentDisposition.match(/filename\*?=(?:UTF-8'')?"?([^";]+)"?/i);
            const filename = filenameMatch ? decodeURIComponent(filenameMatch[1]) : "pipelines-migration.zip";
            const blob = await response.blob();
            const objectUrl = URL.createObjectURL(blob);
            const anchor = document.createElement("a");
            anchor.href = objectUrl;
            anchor.download = filename;
            anchor.rel = "noopener";
            document.body.appendChild(anchor);
            anchor.click();
            document.body.removeChild(anchor);
            // Revoke after the browser has had a chance to start the download.
            setTimeout(function () { URL.revokeObjectURL(objectUrl); }, 1000);
            return JSON.stringify({ ok: true, status: response.status, body: JSON.stringify({ message: "Export started.", filename: filename }) });
        } catch (error) {
            return JSON.stringify({ ok: false, status: 0, body: JSON.stringify({ message: error.message }) });
        }
    },
    clearUpload(inputId) {
        selectedMigrationFiles.delete(inputId);
        const input = document.getElementById(inputId);
        if (input) input.value = "";
    }
};
