(function () {
    console.log("[mobile-menu] loaded");

    function toggleMenu(event) {
        const button = event.target.closest(".mobile-menu-toggle");

        if (!button) {
            return;
        }

        const nav = document.querySelector("#main-navigation");

        if (!nav) {
            console.warn("[mobile-menu] main-navigation not found");
            return;
        }

        event.preventDefault();
        event.stopPropagation();

        const isOpen = nav.classList.toggle("is-open");

        button.classList.toggle("is-open", isOpen);
        button.setAttribute("aria-expanded", String(isOpen));

        console.log("[mobile-menu] clicked", { isOpen });
    }

    document.addEventListener("click", toggleMenu, true);

    window.mobileMenuDebug = function () {
        const button = document.querySelector(".mobile-menu-toggle");
        const nav = document.querySelector("#main-navigation");

        console.log("[mobile-menu] debug", {
            buttonFound: Boolean(button),
            navFound: Boolean(nav),
            navClasses: nav ? nav.className : null
        });

        if (nav) {
            nav.classList.toggle("is-open");
        }
    };
})();