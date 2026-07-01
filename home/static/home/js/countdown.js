document.addEventListener("DOMContentLoaded", function () {
    const box = document.querySelector(".event-image[data-event-date]");

    if (!box) {
        return;
    }

    const date = box.dataset.eventDate;
    const time = box.dataset.eventTime || "00:00:00";
    const target = new Date(date + "T" + time).getTime();

    function setCountdownValue(id, value) {
        const element = document.getElementById(id);

        if (element) {
            element.textContent = value;
        }
    }

    function updateCountdown() {
        const diff = target - Date.now();

        if (diff <= 0 || Number.isNaN(diff)) {
            setCountdownValue("cd-days", "0");
            setCountdownValue("cd-hours", "00");
            setCountdownValue("cd-minutes", "00");
            setCountdownValue("cd-seconds", "00");
            return;
        }

        setCountdownValue("cd-days", Math.floor(diff / 86400000));
        setCountdownValue("cd-hours", String(Math.floor(diff / 3600000) % 24).padStart(2, "0"));
        setCountdownValue("cd-minutes", String(Math.floor(diff / 60000) % 60).padStart(2, "0"));
        setCountdownValue("cd-seconds", String(Math.floor(diff / 1000) % 60).padStart(2, "0"));
    }

    updateCountdown();
    setInterval(updateCountdown, 1000);
});