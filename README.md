# PlayZone Reservas - Arquitectura Web de 3 Capas en AWS (MS)

Implementación de una arquitectura web altamente disponible y tolerante a fallos en AWS Academy (región `us-east-1`).

## Componentes Desplegados
- **Red (`VPC-MS`):** CIDR `10.0.0.0/16` segmentada en 2 Zonas de Disponibilidad (`us-east-1a` y `us-east-1b`), con 2 subredes públicas, 2 subredes privadas, `IGW-MS` y tablas de ruteo diferenciadas (`RTB-Publica-MS`, `RTB-Privada-MS`).
- **Seguridad:** Grupos de seguridad encadenados bajo menor privilegio (`SG-ALB-MS` -> `SG-EC2-MS` -> `SG-RDS-MS`).
- **Cómputo y Escalabilidad:** Application Load Balancer (`ALB-MS`) conectado al Target Group `TG-PlayZone-MS` y Auto Scaling Group (`ASG-MS`, min: 2, max: 4) basado en `LT-PlayZone-MS`.
- **Base de Datos:** Amazon RDS MySQL 8.0 Multi-AZ (`rds-playzone-ms`) aislada en subredes privadas (`db-subnet-group-ms`).
- **Almacenamiento Estático:** Bucket Amazon S3 (`s3-estaticos-ms`) para recursos gráficos de la interfaz web.
