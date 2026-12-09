#!/bin/bash
# Script de aprovisionamiento automático para Launch Template LT-PlayZone-MS
dnf update -y
dnf install -y httpd php php-mysqli
systemctl start httpd
systemctl enable httpd

cat << 'EOF' > /var/www/html/index.php
<?php
$host   = getenv('DB_HOST') ?: "rds-playzone-ms.ctzbfqnrd5ib.us-east-1.rds.amazonaws.com";
$user   = getenv('DB_USER') ?: "admin";
$pass   = getenv('DB_PASS') ?: "TU_PASSWORD_AQUI";
$db     = getenv('DB_NAME') ?: "playzone";
$banner = "https://s3-estaticos-ms.s3.us-east-1.amazonaws.com/banner.png";

// Obtener metadatos de la instancia (IMDSv2) para demostrar balanceo Multi-AZ
$token = @file_get_contents("http://169.254.169.254/latest/api/token", false, stream_context_create([
    'http' => ['method' => 'PUT', 'header' => "X-aws-ec2-metadata-token-ttl-seconds: 21600\r\n", 'timeout' => 1]
]));
$ctx = stream_context_create(['http' => ['header' => "X-aws-ec2-metadata-token: $token\r\n", 'timeout' => 1]]);
$instance_id = @file_get_contents("http://169.254.169.254/latest/meta-data/instance-id", false, $ctx) ?: "local";
$az = @file_get_contents("http://169.254.169.254/latest/meta-data/placement/availability-zone", false, $ctx) ?: "us-east-1";

$conn = new mysqli($host, $user, $pass, $db);
if ($conn->connect_error) {
    die("Error de conexión RDS: " . $conn->connect_error);
}

// Crear esquema e insertar recursos iniciales automáticamente si no existen
$conn->query("CREATE TABLE IF NOT EXISTS recursos (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    tipo VARCHAR(50) NOT NULL,
    precio INT NOT NULL
)");
$conn->query("CREATE TABLE IF NOT EXISTS reservas (
    id INT AUTO_INCREMENT PRIMARY KEY,
    cliente VARCHAR(100) NOT NULL,
    recurso_id INT NOT NULL,
    fecha DATE NOT NULL,
    hora VARCHAR(10) NOT NULL,
    creado_en TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (recurso_id) REFERENCES recursos(id)
)");

$res_check = $conn->query("SELECT COUNT(*) as total FROM recursos");
if ($res_check->fetch_assoc()['total'] == 0) {
    $conn->query("INSERT INTO recursos (nombre, tipo, precio) VALUES
        ('Cancha Fútbol 7 - Norte', 'Deporte', 25000),
        ('Cancha Pádel Techada 1', 'Deporte', 18000),
        ('Sala Gamer Pro PS5/PC', 'Gaming', 12000)");
}

$mensaje = "";
if ($_SERVER["REQUEST_METHOD"] === "POST" && !empty($_POST['cliente'])) {
    $stmt = $conn->prepare("INSERT INTO reservas (cliente, recurso_id, fecha, hora) VALUES (?, ?, ?, ?)");
    $stmt->bind_param("siss", $_POST['cliente'], $_POST['recurso_id'], $_POST['fecha'], $_POST['hora']);
    if ($stmt->execute()) {
        $mensaje = "Reserva confirmada con éxito en RDS Multi-AZ.";
    }
    $stmt->close();
}

$recursos = $conn->query("SELECT * FROM recursos");
$reservas = $conn->query("SELECT r.id, r.cliente, rec.nombre AS cancha, rec.precio, r.fecha, r.hora 
                          FROM reservas r JOIN recursos rec ON r.recurso_id = rec.id ORDER BY r.id DESC");
?>
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <title>PlayZone Reservas - Arquitectura 3 Capas AWS (MS)</title>
    <style>
        body { font-family: Arial, sans-serif; background: #f4f6f9; margin: 0; padding: 20px; }
        .container { max-width: 850px; margin: auto; background: #fff; padding: 25px; border-radius: 10px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
        .badge { background: #232f3e; color: #ff9900; padding: 8px 14px; border-radius: 6px; font-size: 13px; display: inline-block; margin-bottom: 15px; }
        img.banner { width: 100%; max-height: 220px; object-fit: cover; border-radius: 8px; margin-bottom: 15px; }
        form { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; margin-bottom: 25px; }
        input, select, button { padding: 10px; border: 1px solid #ccc; border-radius: 5px; font-size: 14px; }
        button { grid-column: span 2; background: #ff9900; color: #111; font-weight: bold; border: none; cursor: pointer; }
        table { width: 100%; border-collapse: collapse; margin-top: 10px; }
        th, td { padding: 10px; border-bottom: 1px solid #ddd; text-align: left; }
        th { background: #232f3e; color: #fff; }
        .ok { background: #d4edda; color: #155724; padding: 10px; border-radius: 5px; margin-bottom: 15px; }
    </style>
</head>
<body>
<div class="container">
    <div class="badge">Servidor EC2: <strong><?= htmlspecialchars($instance_id) ?></strong> | AZ: <strong><?= htmlspecialchars($az) ?></strong></div>
    <h1>PlayZone Reservas (Arquitectura 3 Capas - MS)</h1>
    <img class="banner" src="<?= $banner ?>" alt="Banner PlayZone S3">
    <?php if ($mensaje): ?><div class="ok"><?= $mensaje ?></div><?php endif; ?>

    <h3>Nueva Reserva</h3>
    <form method="POST">
        <input type="text" name="cliente" placeholder="Nombre del cliente" required>
        <select name="recurso_id" required>
            <?php while($row = $recursos->fetch_assoc()): ?>
                <option value="<?= $row['id'] ?>"><?= htmlspecialchars($row['nombre']) ?> ($<?= number_format($row['precio'],0,',','.') ?>)</option>
            <?php endwhile; ?>
        </select>
        <input type="date" name="fecha" required value="<?= date('Y-m-d') ?>">
        <select name="hora" required>
            <option value="18:00">18:00 hrs</option>
            <option value="19:00">19:00 hrs</option>
            <option value="20:00">20:00 hrs</option>
            <option value="21:00">21:00 hrs</option>
        </select>
        <button type="submit">Registrar Reserva</button>
    </form>

    <h3>Reservas Confirmadas (RDS MySQL Multi-AZ)</h3>
    <table>
        <tr><th>ID</th><th>Cliente</th><th>Cancha / Sala</th><th>Fecha</th><th>Hora</th><th>Valor</th></tr>
        <?php while($r = $reservas->fetch_assoc()): ?>
            <tr>
                <td><?= $r['id'] ?></td>
                <td><?= htmlspecialchars($r['cliente']) ?></td>
                <td><?= htmlspecialchars($r['cancha']) ?></td>
                <td><?= $r['fecha'] ?></td>
                <td><?= $r['hora'] ?></td>
                <td>$<?= number_format($r['precio'],0,',','.') ?></td>
            </tr>
        <?php endwhile; ?>
    </table>
</div>
</body>
</html>
EOF
