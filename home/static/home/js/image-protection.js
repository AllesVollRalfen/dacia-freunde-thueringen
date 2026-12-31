// A deterrent on public pages. Access to original files is controlled by nginx.
(function () {
    function preventImageAction(event) {
        if (event.target instanceof Element &&
            event.target.matches("img, .site-header, .event-image")) {
            event.preventDefault();
        }
    }

    document.addEventListener("contextmenu", preventImageAction);
    document.addEventListener("dragstart", preventImageAction);
})();
