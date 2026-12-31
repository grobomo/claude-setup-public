# Lesson: enforce a browser URL allow list outside the browser, per uid (#4437)
Topics: security

A list inside the browser is changed by the thing it limits. Put it in a proxy the worker uid cannot edit and drop all other egress of that uid with nftables `meta skuid`; the list is per origin, as a proxy sees only host and port for HTTPS.
