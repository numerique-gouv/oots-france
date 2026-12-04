// Swagger UI mounted on the description this deployment serves. Without
// `validatorUrl: null` it sends the description to validator.swagger.io to
// draw a badge, a request to another origin.
(() => {
  const root = document.getElementById("swagger-ui")

  window.SwaggerUIBundle({
    url: root.dataset.descriptionUrl,
    domNode: root,
    validatorUrl: null,
    deepLinking: true,
  })
})()
