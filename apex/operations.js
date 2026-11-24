const operation = document.getElementById("P1_OPERATION");
if (operation) {
    const operationFields = {
        ORDER: ["REASON", "ORDER", "CUSTOMER", "SKU", "LOCATION", "QUANTITY"],
        ADD_LINE: ["REASON", "ORDER", "SKU", "LOCATION", "LINE", "QUANTITY"],
        RECEIVE: ["REASON", "SKU", "LOCATION", "QUANTITY"],
        SHIP: ["REASON", "LINE", "QUANTITY"],
        CANCEL: ["REASON", "LINE"],
        PRODUCT: ["SKU", "NAME"],
        LOCATION: ["LOCATION", "NAME"]
    };
    const fields = ["REASON", "ORDER", "CUSTOMER", "SKU", "LOCATION", "LINE", "QUANTITY", "NAME"];
    const showFields = () => {
        const visible = operationFields[operation.value] || [];
        for (const field of fields) {
            const control = document.getElementById("P1_" + field);
            const container = document.getElementById("P1_" + field + "_CONTAINER");
            if (control && container) {
                container.hidden = !visible.includes(field);
                if (container.hidden) control.value = "";
            }
        }
    };
    operation.addEventListener("change", showFields);
    showFields();
}
