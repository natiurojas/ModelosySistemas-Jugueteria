
const express = require("express");
const cors = require("cors");
const path = require("path");

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors());

const publicPath = "./"

// Servir archivos estáticos
app.use(express.static(publicPath));

// Ruta principal
app.get("/", (req, res) => {
    res.sendFile(path.join(publicPath, "index.html"));
});

// Iniciar servidor
app.listen(PORT, "0.0.0.0", () => {
    console.log(`Servidor iniciado en http://localhost:${PORT}`);
    console.log(`Carpeta pública: ${publicPath}`);
});
