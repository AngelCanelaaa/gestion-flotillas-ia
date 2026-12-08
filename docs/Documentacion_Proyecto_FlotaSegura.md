# FlotaSegura AI
## Sistema de Gestión de Flotas con Detección de Fatiga mediante Visión Artificial

### Documento Técnico Integral del Ciclo de Vida del Proyecto
*Estructura híbrida basada en IEEE 830 (Especificación de Requisitos), arc42 (Documentación de Arquitectura) e ISO/IEC 25010 (Calidad de Software)*

---

| Campo | Detalle |
|---|---|
| **Proyecto** | FlotaSegura AI |
| **Versión del documento** | 1.0 (versión final) |
| **Integrantes** | Angel — Tech Lead y Backend de Negocio<br>Katia — Inteligencia Artificial y Datos<br>Isamar — DevOps y Despliegue |
| **Institución** | Instituto Tecnológico de Jiquilpan |
| **Fecha** | Diciembre de 2026 |
| **Repositorio** | https://github.com/AngelCanelaaa/gestion-flotillas-ia |
| **Estado** | Desplegado en Google Cloud Run |

---

## Tabla de Contenido

1. Resumen Ejecutivo
2. Introducción y Objetivos
3. Contexto y Definición del Problema
4. Especificación de Requisitos
5. Arquitectura del Sistema
6. Metodología y Organización del Equipo
7. Desarrollo e Implementación
8. Pruebas y Resultados
9. Conclusiones y Trabajo Futuro
10. Referencias y Anexos

---

## 1. Resumen Ejecutivo

FlotaSegura AI es un ecosistema de microservicios diseñado para reducir el riesgo de accidentes provocados por la somnolencia al volante en flotas de transporte de carga y pasajeros. El sistema captura fotogramas del rostro del conductor, los analiza con un modelo de visión artificial basado en MobileNetV2 —entrenado con 54,892 imágenes y con una precisión de validación de 99.02 %— y determina en milisegundos si existen señales de fatiga, como ojos cerrados o bostezos. Cuando se detecta un evento de riesgo, el sistema lo publica en una cola de mensajes (Redis Streams), un proceso Worker lo consume, guarda la evidencia visual en MongoDB y registra el incidente en el backend de negocio (Django + PostgreSQL), donde queda disponible para el centro de operaciones.

El valor diferencial del proyecto no reside únicamente en el modelo de IA, sino en su arquitectura asíncrona y desacoplada: la detección nunca se bloquea por la lógica de negocio, cada servicio puede escalar de forma independiente y todo el sistema se expone a través de un único punto público (API Gateway) desplegado en Google Cloud Run con integración y despliegue continuos (CI/CD) mediante GitHub Actions. El proyecto se desarrolló bajo el marco Scrum y con una práctica explícita de ingeniería aumentada por IA, en la que el asistente Claude actuó como co-piloto de desarrollo mientras las decisiones de arquitectura, la validación y la responsabilidad final permanecieron en manos del equipo humano.

---

## 2. Introducción y Objetivos

### 2.1. Propósito del documento

Este documento tiene como propósito describir de manera completa, verificable y trazable el ciclo de vida del proyecto FlotaSegura AI: desde la definición del problema y la especificación de requisitos hasta la arquitectura, la implementación, las pruebas y las conclusiones. Está dirigido a tres audiencias:

- **Evaluadores académicos**, que requieren evidencia de rigor metodológico y cumplimiento de estándares.
- **Desarrolladores futuros**, que necesitan comprender la arquitectura para mantener o extender el sistema.
- **Reclutadores y revisores de portafolio**, interesados en las decisiones técnicas y en el rol de cada integrante.

El documento combina tres marcos de referencia: IEEE 830 para la especificación de requisitos (secciones 2 y 4), arc42 para la documentación de arquitectura (sección 5) e ISO/IEC 25010 para la definición de atributos de calidad (requisitos no funcionales y evaluación en la sección 8).

### 2.2. Alcance del sistema

**El sistema incluye:**

- Un backend de negocio en Django con API REST para gestionar vehículos (identificados por VIN inmutable), choferes, viajes, rutas, mantenimientos e incidentes, protegido con autenticación JWT.
- Un servicio de inferencia en FastAPI que recibe imágenes, las preprocesa y ejecuta un modelo MobileNetV2 con doble predicción (ojos y boca).
- Un canal de mensajería asíncrona basado en Redis Streams (`fatiga_stream`).
- Un Worker en Python que consume eventos, persiste evidencias en MongoDB y crea incidentes en Django.
- Una landing page interactiva con demostración en vivo mediante la cámara web del usuario, dashboard de operaciones y visualización de la arquitectura.
- Infraestructura contenerizada con Docker, desplegada en Google Cloud Run detrás de un API Gateway, con pipelines de CI/CD en GitHub Actions.

**El sistema no incluye (fuera de alcance de esta versión):**

- Hardware embebido dentro del vehículo (cámaras dedicadas, cómputo en el borde). La captura se simula con la cámara web del navegador.
- Intervención física sobre el vehículo (frenado, alarmas sonoras en cabina).
- Aplicación móvil nativa para choferes o supervisores.
- Detección nocturna con cámaras infrarrojas.
- Certificación regulatoria o validación clínica del modelo.

### 2.3. Objetivos

**Objetivo general**

Desarrollar un sistema distribuido de gestión de flotas capaz de detectar señales de fatiga en conductores mediante visión artificial y notificar de forma asíncrona al centro de operaciones, con una arquitectura de microservicios desplegada en la nube.

**Objetivos específicos**

| ID | Objetivo específico | Indicador de cumplimiento |
|---|---|---|
| OE-01 | Construir un backend de negocio seguro para la gestión de flota | API REST con JWT y CRUD de las entidades principales |
| OE-02 | Entrenar un modelo de clasificación de estados faciales de fatiga | Precisión ≥ 95 % en el conjunto de validación |
| OE-03 | Exponer el modelo como servicio de inferencia de baja latencia | Respuesta por fotograma < 1 segundo |
| OE-04 | Desacoplar la detección de la lógica de negocio | Comunicación vía Redis Streams y Worker independiente |
| OE-05 | Desplegar el sistema en la nube con un único punto de entrada | Servicios en Cloud Run detrás de API Gateway |
| OE-06 | Automatizar las pruebas y el despliegue | Pipeline de GitHub Actions funcional |
| OE-07 | Ofrecer una interfaz demostrable para usuarios no técnicos | Landing page con demo en vivo pública |

### 2.4. Glosario de términos

| Término | Definición |
|---|---|
| **VIN** | *Vehicle Identification Number*. Número de 17 caracteres que identifica de forma única a un vehículo. En el sistema es un campo inmutable una vez registrado. |
| **EAR** | *Eye Aspect Ratio*. Relación geométrica entre la altura y la anchura del ojo; valores bajos sostenidos indican ojos cerrados. En este proyecto se usa como concepto que guía el análisis de la región ocular. |
| **MAR** | *Mouth Aspect Ratio*. Relación análoga aplicada a la boca; valores altos indican apertura amplia, asociada al bostezo. |
| **JWT** | *JSON Web Token*. Estándar de token firmado para autenticación sin estado. Se implementa con la librería `djangorestframework-simplejwt`. |
| **Redis Streams** | Estructura de datos de Redis que funciona como registro de eventos en modo *append-only*, con soporte para grupos de consumidores y confirmación de mensajes. |
| **Worker** | Proceso independiente que consume eventos de la cola y ejecuta tareas en segundo plano. |
| **MobileNetV2** | Arquitectura de red neuronal convolucional ligera, diseñada para dispositivos con recursos limitados, basada en bloques residuales invertidos. |
| **Transfer Learning** | Técnica que reutiliza un modelo preentrenado (por ejemplo, en ImageNet) y lo ajusta a una tarea específica. |
| **Haar Cascade** | Método clásico de detección de objetos de OpenCV, usado aquí para localizar el rostro y sus regiones. |
| **CLAHE** | *Contrast Limited Adaptive Histogram Equalization*. Técnica de ecualización de contraste local que mejora la imagen en condiciones de iluminación desigual. |
| **API Gateway** | Componente que actúa como único punto público de entrada y enruta las peticiones hacia los servicios internos. |
| **Cloud Run** | Servicio administrado de Google Cloud para ejecutar contenedores sin gestionar servidores. |
| **CI/CD** | Integración y despliegue continuos: automatización de pruebas, construcción y publicación del software. |
| **WIF** | *Workload Identity Federation*. Mecanismo de GCP que permite a sistemas externos (como GitHub Actions) autenticarse sin llaves de servicio estáticas. |
| **CORS** | *Cross-Origin Resource Sharing*. Política del navegador que controla qué orígenes pueden consumir una API. |
| **Microsueño** | Episodio breve e involuntario de sueño, de uno a varios segundos, durante el cual la persona pierde la conciencia del entorno. |

---

## 3. Contexto y Definición del Problema

### 3.1. Problemática de la fatiga al volante

La somnolencia al volante es un factor de riesgo ampliamente documentado en la seguridad vial. Diversos organismos han estimado su impacto:

- La *National Highway Traffic Safety Administration* (NHTSA) de Estados Unidos ha reportado que, en un año típico, decenas de miles de choques policialmente reportados involucran a conductores somnolientos, con cientos de víctimas mortales anuales, y reconoce que estas cifras están subestimadas porque la somnolencia es difícil de comprobar después de un accidente.
- Estudios naturalísticos de la *AAA Foundation for Traffic Safety*, basados en cámaras dentro de vehículos, estimaron que la somnolencia está presente en una proporción considerablemente mayor de choques de lo que reflejan las estadísticas oficiales.
- En el transporte de carga, las jornadas extensas, los horarios nocturnos y la presión por cumplir tiempos de entrega aumentan la exposición al riesgo.

> **Nota metodológica:** las cifras exactas varían según el año, el país y la metodología. Se recomienda consultar las fuentes primarias listadas en la sección 10 antes de citar valores puntuales.

La gravedad del problema se entiende con un cálculo simple. A 90 km/h, un vehículo recorre 25 metros por segundo. Un microsueño de 2 a 4 segundos equivale a recorrer **entre 50 y 100 metros sin control**. En un vehículo de carga pesado, esa distancia basta para salir del carril, invadir el sentido contrario o impactar a otro vehículo sin ninguna reacción de frenado.

Las consecuencias abarcan pérdidas humanas, lesiones graves, daño a la carga, costos de seguros, responsabilidad legal para la empresa y afectaciones reputacionales. El problema operativo central es que **los supervisores no pueden vigilar a cada conductor en tiempo real**, y los incidentes suelen conocerse después de que ocurrieron, no durante su desarrollo.

### 3.2. Justificación de la solución tecnológica

Las alternativas tradicionales presentan limitaciones claras:

| Alternativa | Limitación |
|---|---|
| Políticas de descanso obligatorio | Dependen del cumplimiento del conductor y no detectan fatiga real |
| Supervisión por radio o llamadas | No es escalable y distrae al conductor |
| Bitácoras manuales | Registran la jornada, no el estado fisiológico |
| Sistemas comerciales dedicados | Costo elevado por unidad y dependencia de proveedor |

La visión artificial permite observar indicadores fisiológicos directos (cierre prolongado de ojos, bostezo) de manera continua y no invasiva, usando hardware de bajo costo. Al combinarla con una arquitectura de microservicios en la nube, el sistema traslada la información del vehículo al centro de operaciones en segundos, lo que convierte un riesgo invisible en un **evento accionable y trazable**.

### 3.3. Stakeholders

| Stakeholder | Interés principal | Cómo lo atiende el sistema |
|---|---|---|
| **Dueños de flota** | Reducir accidentes, costos y responsabilidad legal | Registro histórico de incidentes y evidencias |
| **Choferes** | Llegar a salvo; no sentirse vigilados de forma punitiva | Detección orientada a la prevención, no a la sanción |
| **Administradores / centro de operaciones** | Visibilidad en tiempo real de la flota | Dashboard con KPIs e incidentes recientes |
| **Personal de mantenimiento** | Control del estado mecánico de las unidades | Módulo de mantenimientos ligado al VIN |
| **Equipo de desarrollo** | Sistema mantenible y escalable | Arquitectura desacoplada y documentada |
| **Evaluadores académicos** | Rigor técnico y metodológico | Este documento, el repositorio y la demo pública |

---

## 4. Especificación de Requisitos (IEEE 830)

### 4.1. Requisitos Funcionales

| ID | Nombre | Descripción | Prioridad | Servicio responsable |
|---|---|---|---|---|
| **RF-01** | Gestión de flota | El sistema debe permitir crear, consultar, actualizar y dar de baja vehículos. El VIN es obligatorio, único y no puede modificarse después del registro. | Alta | Django |
| **RF-02** | Gestión de choferes, viajes y rutas | El sistema debe registrar choferes, asignarlos a viajes y asociar cada viaje a una ruta y a un vehículo. | Alta | Django |
| **RF-03** | Autenticación y autorización | Los endpoints de negocio deben requerir un token JWT válido. El sistema debe emitir tokens de acceso y de renovación. | Alta | Django (simplejwt) |
| **RF-04** | Detección de fatiga por imagen | El sistema debe recibir una imagen (`multipart/form-data`) en `POST /api/ia/predict` y devolver la clase detectada, su probabilidad y el tiempo de inferencia. | Alta | FastAPI |
| **RF-05** | Registro asíncrono de incidentes | Cuando la predicción indique fatiga (`ojo_cerrado` o `bostezo`), el sistema debe publicar un evento en `fatiga_stream`, persistir la evidencia visual en MongoDB y crear un incidente en PostgreSQL sin bloquear la respuesta al cliente. | Alta | FastAPI, Redis, Worker |
| **RF-06** | Consulta y visualización de incidentes | El sistema debe exponer los incidentes mediante `GET /api/incidentes/` y presentarlos en un dashboard con indicadores (vehículos activos, alertas de fatiga, viajes en curso). | Media | Django, Frontend |

**Detalle de RF-04 (contrato de respuesta esperado):**

```json
{
  "clase": "bostezo",
  "probabilidad": 0.998,
  "tiempo_inferencia_ms": 412
}
```

**Detalle de RF-05 (criterios de aceptación):**

1. La respuesta HTTP de `/api/ia/predict` no espera a que el incidente se guarde en Django.
2. Si el Worker no está disponible, los eventos permanecen en el stream y se procesan cuando se recupera.
3. Cada incidente en PostgreSQL debe poder relacionarse con su evidencia en MongoDB mediante un identificador.

### 4.2. Requisitos No Funcionales (ISO/IEC 25010)

| ID | Característica ISO 25010 | Requisito | Métrica de verificación |
|---|---|---|---|
| **RNF-01** | Eficiencia de desempeño | La inferencia de un fotograma debe completarse en menos de 1 segundo de extremo a extremo. | Latencia observada de 300–800 ms |
| **RNF-02** | Seguridad | Solo el API Gateway es público; los servicios internos no se exponen directamente. Los endpoints de negocio exigen JWT. Las credenciales se gestionan como secretos, nunca en el repositorio. | Revisión de configuración de Cloud Run e IAM; pruebas de acceso sin token (401) |
| **RNF-03** | Fiabilidad (tolerancia a fallos) | Una falla del Worker o de Django no debe impedir que el servicio de IA siga respondiendo. | Prueba de detener el Worker y verificar que la IA continúa operando |
| **RNF-04** | Mantenibilidad y portabilidad | Cada servicio se construye en su propia imagen Docker y se despliega de forma independiente mediante CI/CD. | Pipeline de GitHub Actions por servicio |

Además, se consideraron de forma secundaria la **usabilidad** (la demo funciona con un solo botón y muestra mensajes claros de error de cámara o de red) y la **compatibilidad** (la landing page usa HTML, CSS y JavaScript estándar sin dependencias de framework).

### 4.3. Restricciones y Supuestos

**Restricciones**

- Presupuesto académico: se priorizaron servicios con capa gratuita o de pago por uso (Cloud Run escala a cero).
- Tiempo limitado a tres sprints.
- El navegador solo concede acceso a la cámara en contextos seguros (HTTPS o `localhost`).
- El modelo debe ser lo bastante ligero para ejecutarse en CPU dentro de un contenedor sin GPU.

**Supuestos**

- El conductor está razonablemente frente a la cámara y con iluminación suficiente.
- La conexión de red del vehículo permite enviar al menos un fotograma por segundo.
- Los datos de entrenamiento representan de forma aceptable la variedad de rostros y condiciones esperadas.

---

## 5. Arquitectura del Sistema (arc42)

### 5.1. Visión General

```
                         ┌──────────────────────────┐
  Navegador / Cámara ──▶ │       API Gateway        │  (único punto público)
                         └─────┬──────────────┬─────┘
                               │              │
                 /api/ia/*     ▼              ▼   /api/* (negocio)
                     ┌────────────────┐   ┌────────────────────┐
                     │ FastAPI (IA)   │   │ Django + DRF + JWT │
                     │ MobileNetV2    │   │                    │
                     └───────┬────────┘   └─────────┬──────────┘
                             │ XADD                  │
                             ▼                       ▼
                     ┌────────────────┐      ┌──────────────┐
                     │ Redis Streams  │      │  PostgreSQL  │
                     │ fatiga_stream  │      │ (relacional) │
                     └───────┬────────┘      └──────▲───────┘
                             │ XREADGROUP            │ POST /api/incidentes/
                             ▼                       │
                     ┌────────────────┐              │
                     │     Worker     │──────────────┘
                     │    (Python)    │
                     └───────┬────────┘
                             │ insert
                             ▼
                     ┌────────────────┐
                     │    MongoDB     │  (evidencias y eventos)
                     └────────────────┘
```

El sistema se organiza en cinco piezas con una responsabilidad cada una: la **IA** detecta, **Redis** transporta, el **Worker** procesa, **PostgreSQL** guarda el modelo de negocio y **MongoDB** guarda las evidencias. El **API Gateway** unifica el acceso externo.

### 5.2. Decisiones de Diseño

| Decisión | Alternativas consideradas | Justificación |
|---|---|---|
| **Arquitectura de microservicios** | Monolito Django con el modelo integrado | La inferencia consume CPU y memoria de forma distinta a la lógica CRUD. Separarlas permite escalar la IA sin escalar el backend y aislar fallos. |
| **Django para el negocio** | Flask, Node.js | Django ofrece ORM, migraciones, panel de administración y Django REST Framework, lo que acelera el modelado de entidades relacionales con validaciones. |
| **FastAPI para la IA** | Flask, servir el modelo desde Django | FastAPI es asíncrono, ligero, valida entradas automáticamente y genera documentación OpenAPI. Su tiempo de arranque es menor, lo que ayuda en Cloud Run. |
| **Redis Streams como mensajería** | RabbitMQ, Kafka, Google Pub/Sub, llamada HTTP directa | Redis Streams ofrece persistencia de mensajes, grupos de consumidores y confirmación (ACK) con una operación mucho más sencilla que Kafka o RabbitMQ para el tamaño del proyecto. La llamada HTTP directa se descartó porque acoplaría la latencia de la IA a la del backend. |
| **PostgreSQL + MongoDB (persistencia políglota)** | Solo PostgreSQL | Las entidades de negocio requieren integridad referencial (PostgreSQL). Las evidencias son documentos heterogéneos con imágenes y métricas variables (MongoDB). |
| **MobileNetV2 con transfer learning** | ResNet50, VGG16, CNN desde cero | MobileNetV2 ofrece una relación precisión/costo muy favorable para inferencia en CPU, con un número reducido de parámetros. |
| **API Gateway como único punto público** | Exponer cada servicio | Reduce la superficie de ataque, centraliza CORS y simplifica el consumo desde el frontend. |
| **Frontend en HTML/CSS/JS puro** | React, Vue | La landing page es principalmente demostrativa; evitar un framework simplifica el despliegue en GitHub Pages y elimina el paso de compilación. |

### 5.3. Vista de Bloques de Construcción

**Nivel 1 — Servicios**

| Bloque | Tecnología | Responsabilidad | Entradas | Salidas |
|---|---|---|---|---|
| API Gateway | Cloud Run | Enrutar peticiones externas, punto único de acceso | HTTPS público | Peticiones a servicios internos |
| Servicio de IA | FastAPI, TensorFlow/Keras, OpenCV | Preprocesar imagen, ejecutar el modelo, publicar eventos de fatiga | Imagen JPEG | JSON de predicción; evento en Redis |
| Mensajería | Redis Streams | Almacenar temporalmente y entregar eventos | `XADD` desde la IA | Mensajes al grupo de consumidores |
| Worker | Python | Consumir, validar, enriquecer y persistir eventos | Mensajes de `fatiga_stream` | Documento en MongoDB; incidente en Django |
| Backend de negocio | Django, DRF, simplejwt | Gestión de flota, seguridad, incidentes | Peticiones REST autenticadas | JSON; registros en PostgreSQL |
| Base relacional | PostgreSQL | Datos de negocio con integridad referencial | ORM de Django | — |
| Base documental | MongoDB | Evidencias visuales e histórico de eventos | Worker | — |
| Frontend | HTML/CSS/JS, GitHub Pages | Demo en vivo, dashboard y presentación | Cámara del usuario; API | Visualización |

**Nivel 2 — Modelo de dominio del backend de negocio**

| Entidad | Atributos principales | Relaciones |
|---|---|---|
| Vehículo | VIN (inmutable, único), placa, marca, modelo, año, estado | 1:N con Viaje, Mantenimiento |
| Chofer | Nombre, licencia, vigencia, contacto, estado | 1:N con Viaje |
| Ruta | Origen, destino, distancia estimada | 1:N con Viaje |
| Viaje | Fecha de inicio y fin, estado | N:1 con Vehículo, Chofer y Ruta; 1:N con Incidente |
| Mantenimiento | Tipo, fecha, kilometraje, costo, descripción | N:1 con Vehículo |
| Incidente | Tipo de evento, probabilidad, fecha y hora, estado, referencia a evidencia | N:1 con Viaje / Chofer |

La inmutabilidad del VIN se aplica a nivel de serializador y de modelo: cualquier intento de modificarlo en una actualización se rechaza, lo que garantiza que el historial de mantenimientos e incidentes de una unidad física no pueda reasignarse a otra.

**Nivel 2 — Pipeline del servicio de IA**

1. Recepción de la imagen y decodificación con OpenCV.
2. Conversión a escala de grises y detección de rostro con Haar Cascade.
3. Extracción de las regiones de interés: ojos y boca.
4. Mejora de contraste con CLAHE.
5. Redimensionado a 224 × 224 píxeles y normalización según MobileNetV2.
6. **Doble predicción:** clasificación de la región ocular (`ojo_abierto` / `ojo_cerrado`) y de la región bucal (`bostezo` / `no_bostezo`).
7. Combinación de resultados, medición del tiempo de inferencia y respuesta JSON.
8. Si se detecta fatiga, publicación del evento en `fatiga_stream`.

### 5.4. Vista de Runtime: flujo de un incidente

| Paso | Actor | Acción | Tipo |
|---|---|---|---|
| 1 | Conductor | Bosteza frente a la cámara | — |
| 2 | Frontend | Captura un fotograma del `<video>` en un `<canvas>` y lo convierte a JPEG | Local |
| 3 | Frontend | Envía `POST /api/ia/predict` con el campo `file` | Síncrono (HTTPS) |
| 4 | API Gateway | Enruta la petición al servicio de IA | Síncrono |
| 5 | FastAPI | Preprocesa: Haar Cascade → CLAHE → resize 224 × 224 | Síncrono |
| 6 | MobileNetV2 | Predice `{"clase": "bostezo", "probabilidad": 0.998}` | Síncrono |
| 7 | FastAPI | Publica el evento en `fatiga_stream` (`XADD`) | Asíncrono |
| 8 | FastAPI | Devuelve la respuesta al frontend, que muestra la alerta | Síncrono |
| 9 | Worker | Lee el evento del grupo de consumidores | Asíncrono |
| 10 | Worker | Guarda la evidencia visual y las métricas en MongoDB | Asíncrono |
| 11 | Worker | Envía `POST` autenticado a Django para crear el incidente | Asíncrono |
| 12 | Django | Valida y persiste el incidente en PostgreSQL | Asíncrono |
| 13 | Worker | Confirma el mensaje (`XACK`) | Asíncrono |
| 14 | Dashboard | Consulta `GET /api/incidentes/` y muestra el nuevo incidente | Síncrono |

El punto crítico de esta vista es que **los pasos 9 a 13 ocurren fuera del ciclo de petición-respuesta del paso 3**. El usuario recibe la alerta en pantalla en cuanto el modelo responde, sin esperar a que se escriba en dos bases de datos. Si el Worker se retrasa o falla, el mensaje permanece pendiente en el stream y se procesa más tarde, lo que cumple RNF-03.

### 5.5. Vista de Despliegue

| Componente | Plataforma | Exposición |
|---|---|---|
| API Gateway | Google Cloud Run | Pública (HTTPS) |
| Servicio de IA (FastAPI) | Google Cloud Run | Interna, accesible vía Gateway |
| Backend Django | Google Cloud Run | Interna, accesible vía Gateway |
| Worker | Contenedor en GCP | Sin endpoint público |
| PostgreSQL | Servicio administrado en la nube | Privada |
| MongoDB | Servicio administrado en la nube | Privada |
| Redis | Instancia administrada | Privada |
| Landing page | GitHub Pages | Pública |

**Contenerización.** Cada servicio tiene su propio `Dockerfile` bajo el principio "un servicio, una imagen". Las imágenes se construyen con dependencias fijadas para garantizar builds reproducibles. Para el desarrollo local se utiliza Docker Compose, que levanta todos los servicios y sus bases de datos con un solo comando.

**CI/CD.** El pipeline de GitHub Actions ejecuta, ante cada *push* a la rama principal:

1. Instalación de dependencias y ejecución de pruebas.
2. Construcción de la imagen Docker del servicio modificado.
3. Autenticación en Google Cloud mediante Workload Identity Federation (sin llaves JSON almacenadas en GitHub).
4. Publicación de la imagen en el registro de artefactos.
5. Despliegue de la nueva revisión en Cloud Run.

---

## 6. Metodología y Organización del Equipo

### 6.1. Marco de trabajo Scrum

El proyecto se gestionó con Scrum, dividido en tres sprints de objetivos claros. Los artefactos y ceremonias se adaptaron al contexto académico:

| Elemento Scrum | Implementación en el proyecto |
|---|---|
| Product Backlog | Historias de usuario en JIRA, priorizadas por valor y dependencia técnica |
| Sprint Planning | Selección de historias al inicio de cada sprint y definición del objetivo |
| Daily / seguimiento | Reuniones breves de sincronización y actualización del tablero en JIRA |
| Sprint Review | Demostración funcional del incremento al final de cada sprint |
| Retrospectiva | Identificación de bloqueos y acuerdos de mejora |
| Control de versiones | GitHub con ramas por funcionalidad y *pull requests* revisados |

### 6.2. Roles y responsabilidades

| Integrante | Rol | Responsabilidades principales |
|---|---|---|
| **Angel** | Tech Lead y Backend de Negocio | Definición de la arquitectura general; modelado de entidades en Django; implementación de JWT; integración entre servicios; revisión de código; coordinación del equipo y del backlog |
| **Katia** | IA y Datos | Preparación del dataset de 54,892 imágenes; entrenamiento y evaluación de MobileNetV2; pipeline de preprocesamiento (Haar Cascade, CLAHE); servicio de inferencia en FastAPI |
| **Isamar** | DevOps y Despliegue | Dockerfiles y Docker Compose; configuración de Google Cloud Run y API Gateway; Workload Identity Federation; pipelines de GitHub Actions; gestión de secretos |

Las responsabilidades no fueron compartimentos estancos: la integración Redis–Worker, la depuración de CORS y la preparación de la demo se resolvieron de forma colaborativa.

### 6.3. Metodología de Desarrollo Aumentado por IA

El equipo utilizó de manera deliberada y declarada a **Claude**, un asistente de IA desarrollado por Anthropic, como co-piloto de ingeniería. Consideramos importante documentar esta práctica con transparencia, porque refleja una forma de trabajo cada vez más común en la industria y porque la honestidad sobre las herramientas utilizadas forma parte de la integridad académica.

**Ámbitos en los que se utilizó la IA:**

| Ámbito | Uso concreto |
|---|---|
| Aceleración del desarrollo | Generación de código base (*boilerplate*), serializadores, configuraciones de Docker y plantillas de pipelines |
| Diseño de interfaz | Iteración sobre la landing page: hero animado, demo en vivo, dashboard, visualización de la arquitectura y pulido visual |
| Resolución de errores | Diagnóstico de errores de CORS, configuración de WIF y problemas de integración entre servicios |
| Documentación | Apoyo en la estructuración y redacción de documentación técnica |

**Principios de control humano aplicados:**

1. **La arquitectura la decidió el equipo.** La elección de microservicios, Redis Streams, persistencia políglota y el flujo de incidentes fueron decisiones humanas; la IA se usó para explorar alternativas y argumentos, no para decidir.
2. **Todo el código generado se revisó y probó.** Ninguna sugerencia se integró sin lectura, comprensión y pruebas, igual que se haría con el código de cualquier colaborador.
3. **El modelo de IA del sistema lo entrenó y evaluó el equipo.** El dataset, el entrenamiento de MobileNetV2 y las métricas son trabajo propio.
4. **La responsabilidad final es humana.** Los errores del sistema son responsabilidad del equipo, no de la herramienta.

**Reflexión crítica.** La IA aceleró considerablemente las tareas repetitivas y la exploración de soluciones, pero también exigió criterio: en varias ocasiones propuso soluciones plausibles que no se ajustaban a la configuración real del proyecto (por ejemplo, nombres de campos o rutas del backend), lo que reforzó la necesidad de verificar contra el sistema real. Concluimos que la IA amplifica la productividad de un ingeniero que entiende lo que construye, pero no sustituye ese entendimiento.

---

## 7. Desarrollo e Implementación

### 7.1. Sprint 1: Backend y Seguridad

**Objetivo del sprint:** disponer de un backend funcional y seguro que modele el dominio de la flota.

**Entregables:**

- Proyecto Django con aplicaciones por dominio (vehículos, choferes, viajes, rutas, mantenimientos, incidentes).
- Modelos, migraciones y serializadores de Django REST Framework.
- Regla de negocio: VIN único e inmutable.
- Autenticación JWT con `simplejwt` (tokens de acceso y renovación) y permisos por defecto que exigen autenticación.
- Conexión a PostgreSQL configurada mediante variables de entorno.
- Documentación OpenAPI/Swagger de los endpoints.

**Resultado:** API REST completa para la gestión de flota, verificada con pruebas manuales en Swagger y pruebas automatizadas de los endpoints principales.

### 7.2. Sprint 2: IA y Asincronía

**Objetivo del sprint:** detectar fatiga a partir de imágenes e integrar la detección con el backend sin acoplarlos.

**Entregables:**

- Dataset de 54,892 imágenes organizado por clases (ojos abiertos/cerrados, bostezo/no bostezo), con división en entrenamiento y validación.
- Modelo MobileNetV2 con *transfer learning* desde pesos de ImageNet, capa de clasificación personalizada y ajuste fino. Precisión de validación: **99.02 %**.
- Servicio FastAPI con el pipeline de preprocesamiento y el endpoint `/api/ia/predict`.
- Publicación de eventos en `fatiga_stream` mediante `XADD`.
- Worker con grupo de consumidores (`XREADGROUP`), persistencia en MongoDB, `POST` autenticado a Django y confirmación con `XACK`.

**Resultado:** flujo completo de un incidente funcionando en el entorno local con Docker Compose.

### 7.3. Sprint 3: Despliegue y CI/CD

**Objetivo del sprint:** llevar el sistema a la nube con despliegue automatizado y una interfaz demostrable.

**Entregables:**

- Imágenes Docker optimizadas por servicio.
- Despliegue en Google Cloud Run con API Gateway como único punto público.
- Autenticación de GitHub Actions hacia GCP mediante Workload Identity Federation.
- Pipelines de CI/CD por servicio.
- Landing page pública en GitHub Pages con demo en vivo, dashboard y visualización de la arquitectura.

**Resultado:** sistema accesible públicamente, con documentación Swagger en línea y una demo funcional desde cualquier navegador con cámara.

### 7.4. Desafíos técnicos y soluciones

| Desafío | Síntoma | Causa raíz | Solución aplicada |
|---|---|---|---|
| **CORS en la demo** | El navegador bloqueaba las peticiones de la landing page a la API | El origen de GitHub Pages (y de `localhost` en pruebas) no estaba permitido | Configuración explícita de orígenes permitidos en el API Gateway y los servicios; en el frontend, mensaje claro que indica usar un servidor local o HTTPS |
| **Configuración de WIF** | GitHub Actions no lograba autenticarse en GCP | Proveedor de identidad y vinculación de la cuenta de servicio mal configurados (condiciones de atributos del repositorio) | Revisión del *pool* y proveedor de identidad, ajuste de la condición de atributos y asignación de roles mínimos a la cuenta de servicio |
| **Acceso a la cámara** | La cámara no se activaba al abrir el HTML con doble clic | `getUserMedia` solo funciona en contextos seguros | Uso de Live Server en desarrollo y HTTPS en producción; mensajes de error específicos según el tipo de fallo |
| **Saturación de peticiones** | Con latencias mayores a 1 s, las peticiones se encimaban | El intervalo de 1 fps no esperaba a la respuesta anterior | Bandera `inFlight` en el frontend que omite el fotograma si la petición previa sigue en curso |
| **Arranque en frío** | La primera petición tras un periodo de inactividad tardaba varios segundos | Cloud Run escala a cero y el modelo se carga al iniciar | Carga del modelo una sola vez al arranque del contenedor; documentación del comportamiento esperado en la demo |
| **Dashboard sin token** | `GET /api/incidentes/` devuelve 401 desde la landing pública | El endpoint de negocio exige JWT, como manda RNF-02 | El dashboard intenta la consulta real y, ante cualquier error, conserva datos de demostración en lugar de mostrar un panel vacío |
| **Iluminación variable** | Menor confianza en imágenes oscuras o con contraluz | Bajo contraste en las regiones del rostro | Ecualización con CLAHE en el preprocesamiento |

---

## 8. Pruebas y Resultados

### 8.1. Estrategia de pruebas

| Nivel | Alcance | Herramientas / método |
|---|---|---|
| **Unitarias** | Modelos y serializadores de Django (VIN inmutable, validaciones), funciones de preprocesamiento | Framework de pruebas de Django; pruebas de funciones en Python |
| **De API** | Endpoints de negocio con y sin token; contrato de `/api/ia/predict` | Swagger UI, clientes HTTP de prueba |
| **De integración** | Flujo IA → Redis → Worker → MongoDB/PostgreSQL | Docker Compose local; verificación de registros en ambas bases |
| **De resiliencia** | Detener el Worker y verificar que la IA sigue respondiendo y los eventos se conservan | Pruebas manuales controladas |
| **Del modelo** | Precisión y comportamiento por clase | Conjunto de validación separado |
| **End-to-end / aceptación** | Demo en vivo desde el navegador con cámara real | Landing page pública |
| **Automatizadas en CI** | Ejecución de pruebas en cada *push* | GitHub Actions |

### 8.2. Resultados de la IA

| Métrica | Resultado |
|---|---|
| Arquitectura | MobileNetV2 (transfer learning) |
| Tamaño del dataset | 54,892 imágenes |
| Precisión (*accuracy*) de validación | **99.02 %** |
| Latencia de respuesta observada | **300–800 ms** por fotograma |
| Tamaño de entrada | 224 × 224 píxeles |
| Clases | `ojo_abierto`, `ojo_cerrado`, `bostezo`, `no_bostezo` |
| Ejemplo de salida | `{"clase": "bostezo", "probabilidad": 0.998}` |

**Cumplimiento de requisitos de desempeño:** la latencia de 300–800 ms satisface RNF-01 (< 1 s) y permite el análisis continuo a 1 fotograma por segundo en la demo.

**Limitaciones y amenazas a la validez.** Con espíritu de transparencia académica, señalamos que:

- La precisión de 99.02 % corresponde al conjunto de validación. Si las imágenes de entrenamiento y validación provienen de las mismas personas o sesiones, la métrica puede sobreestimar el desempeño ante conductores nuevos. Una evaluación con sujetos completamente distintos y en condiciones reales de cabina es el siguiente paso.
- En detección de fatiga, el costo de un falso negativo (no detectar un microsueño) es mayor que el de un falso positivo. Por ello se recomienda reportar en versiones futuras la sensibilidad (*recall*) por clase y la matriz de confusión, además de la exactitud global.
- Un solo fotograma no distingue un parpadeo normal de un cierre prolongado. La clasificación por fotograma es la base; la decisión de alerta robusta requiere ventanas temporales (ver sección 9.3).
- La latencia incluye red, Gateway y arranque del contenedor; varía según la conexión y si el servicio estaba inactivo.

### 8.3. Evidencia de funcionamiento

**Demo en Vivo.** La landing page solicita acceso a la cámara al llegar a la sección de demostración. Al pulsar "Iniciar Detección de Fatiga", el navegador captura un fotograma por segundo, lo envía a `/api/ia/predict` y muestra:

- Un banner verde "Conductor alerta" o un banner rojo pulsante "¡ALERTA DE FATIGA!", con número de fotograma y hora.
- Un panel desplegable con la respuesta JSON completa y resaltada, incluido `tiempo_inferencia_ms`, para verificar el contrato técnico.
- Indicadores visuales del estado del análisis (borde iluminado y línea de escaneo).
- Mensajes de error claros si falla la cámara, la red o la API; el análisis se detiene automáticamente tras tres errores consecutivos.

**Dashboard de Operaciones.** Presenta tres indicadores (vehículos activos, alertas de fatiga y viajes en curso) con animación de conteo, y una tabla de últimos incidentes con hora, conductor, unidad, evento y estado (Crítico, En atención, Resuelto). El dashboard intenta obtener los datos reales del endpoint de incidentes y conserva datos de demostración cuando el acceso no está autorizado, de acuerdo con la política de seguridad del backend.

**Documentación interactiva.** Swagger, publicado en el API Gateway, permite probar los endpoints y revisar los contratos de cada servicio.

---

## 9. Conclusiones y Trabajo Futuro

### 9.1. Cumplimiento de los objetivos iniciales

| Objetivo | Estado | Evidencia |
|---|---|---|
| OE-01 Backend seguro | ✅ Cumplido | API Django con JWT y VIN inmutable |
| OE-02 Modelo ≥ 95 % | ✅ Cumplido | 99.02 % en validación |
| OE-03 Latencia < 1 s | ✅ Cumplido | 300–800 ms observados |
| OE-04 Desacoplamiento | ✅ Cumplido | Redis Streams + Worker |
| OE-05 Despliegue en la nube | ✅ Cumplido | Cloud Run + API Gateway |
| OE-06 CI/CD | ✅ Cumplido | GitHub Actions con WIF |
| OE-07 Interfaz demostrable | ✅ Cumplido | Landing page pública con demo en vivo |

El sistema cumple los objetivos planteados como prueba de concepto funcional. Su principal aportación es demostrar que una arquitectura asíncrona y desacoplada permite integrar un modelo de IA con la operación de una flota sin que uno degrade al otro.

### 9.2. Lecciones aprendidas como líder de proyecto

1. **La arquitectura se decide antes que la tecnología.** Definir primero el flujo del incidente (quién detecta, quién transporta, quién persiste) hizo evidente que se necesitaba una cola de mensajes; la elección de Redis vino después.
2. **La integración es el trabajo más subestimado.** Cada servicio funcionaba por separado mucho antes de que el sistema completo lo hiciera. CORS, credenciales y contratos JSON consumieron más tiempo del previsto.
3. **Los contratos entre servicios deben documentarse desde el inicio.** Acordar temprano los nombres de campos y formatos de respuesta habría evitado ajustes de último momento entre el frontend, la IA y el backend.
4. **La seguridad y la demo pública están en tensión.** Proteger los endpoints con JWT es correcto, pero obliga a diseñar cómo mostrar datos a usuarios no autenticados sin debilitar la seguridad.
5. **DevOps no es la última fase.** Automatizar el despliegue desde el tercer sprint funcionó, pero haber contenerizado desde el primer día habría reducido diferencias entre entornos.
6. **La IA como co-piloto exige más criterio, no menos.** Acelera, pero obliga al equipo a entender profundamente lo que integra para detectar sugerencias incorrectas.
7. **Las métricas deben contarse completas.** Una cifra de precisión alta es valiosa solo si se explica cómo se obtuvo y qué limitaciones tiene.

### 9.3. Mejoras futuras

| Mejora | Descripción | Beneficio |
|---|---|---|
| Análisis temporal | Decidir la alerta con ventanas de varios fotogramas (por ejemplo, PERCLOS: porcentaje de tiempo con ojos cerrados) | Distingue parpadeos normales de microsueños y reduce falsos positivos |
| Detección de cabeceo y distracción | Estimación de pose de la cabeza y dirección de la mirada | Cubre más señales de riesgo |
| Detector facial moderno | Sustituir Haar Cascade por detectores basados en redes neuronales o *landmarks* faciales | Mayor robustez ante rotación e iluminación |
| Inferencia en el borde | Ejecutar el modelo en un dispositivo dentro del vehículo (TensorFlow Lite) | Funciona sin conexión y protege la privacidad |
| Aplicación móvil | App para supervisores con notificaciones *push* | Respuesta más rápida del centro de operaciones |
| Alertas en cabina | Señal sonora o vibratoria inmediata al conductor | Intervención directa antes del accidente |
| Notificaciones en tiempo real | WebSockets o Server-Sent Events en el dashboard | Elimina la consulta periódica |
| Métricas ampliadas | Matriz de confusión, *recall* por clase y evaluación con sujetos no vistos | Validación más rigurosa del modelo |
| Privacidad y cumplimiento | Políticas de retención de evidencias, consentimiento informado y anonimización | Alineación con la protección de datos personales |
| Observabilidad | Logs centralizados, métricas y trazas distribuidas | Diagnóstico más rápido en producción |

---

## 10. Referencias y Anexos

### 10.1. Estándares y marcos de referencia

- IEEE Computer Society. *IEEE Std 830-1998: IEEE Recommended Practice for Software Requirements Specifications*. (Reemplazado por ISO/IEC/IEEE 29148, se usó como guía estructural).
- Starke, G. y Hruschka, P. *arc42: Template for documentation of software and system architecture*. https://arc42.org
- ISO/IEC. *ISO/IEC 25010: Systems and software engineering — Systems and software Quality Requirements and Evaluation (SQuaRE) — Product quality model*.
- Schwaber, K. y Sutherland, J. *La Guía de Scrum*. https://scrumguides.org

### 10.2. Referencias técnicas

- Sandler, M., Howard, A., Zhu, M., Zhmoginov, A. y Chen, L.-C. (2018). *MobileNetV2: Inverted Residuals and Linear Bottlenecks*. CVPR.
- Soukupová, T. y Čech, J. (2016). *Real-Time Eye Blink Detection using Facial Landmarks*. (Origen de la métrica EAR).
- Viola, P. y Jones, M. (2001). *Rapid Object Detection using a Boosted Cascade of Simple Features*. CVPR. (Fundamento de Haar Cascade).
- Documentación oficial: Django, Django REST Framework, djangorestframework-simplejwt, FastAPI, TensorFlow/Keras, OpenCV, Redis Streams, MongoDB, PostgreSQL, Docker, Google Cloud Run, GitHub Actions.

### 10.3. Referencias sobre seguridad vial

- National Highway Traffic Safety Administration (NHTSA). *Drowsy Driving*. https://www.nhtsa.gov/risky-driving/drowsy-driving
- AAA Foundation for Traffic Safety. Estudios sobre la prevalencia de la somnolencia en choques. https://aaafoundation.org

### 10.4. Enlaces del proyecto

| Recurso | Enlace |
|---|---|
| Repositorio de GitHub | https://github.com/AngelCanelaaa/gestion-flotillas-ia |
| Documentación de la API (Swagger en GCP) | https://api-gateway-866111945764.us-central1.run.app/api/docs/ |
| Landing Page (Demo en Vivo) | https://angelcanelaaa.github.io/gestion-flotillas-ia/ |

### 10.5. Anexo A — Matriz de trazabilidad de requisitos

| Requisito | Objetivo | Componente | Prueba |
|---|---|---|---|
| RF-01 | OE-01 | Django / PostgreSQL | Unitaria de VIN inmutable; prueba de API |
| RF-02 | OE-01 | Django / PostgreSQL | Pruebas de API |
| RF-03 | OE-01 | simplejwt | Acceso sin token devuelve 401 |
| RF-04 | OE-02, OE-03 | FastAPI / MobileNetV2 | Contrato JSON; medición de latencia |
| RF-05 | OE-04 | Redis / Worker / MongoDB | Integración local; resiliencia del Worker |
| RF-06 | OE-07 | Django / Frontend | Prueba end-to-end del dashboard |
| RNF-01 | OE-03 | FastAPI | `tiempo_inferencia_ms` y latencia observada |
| RNF-02 | OE-05 | API Gateway / IAM / JWT | Revisión de exposición de servicios |
| RNF-03 | OE-04 | Redis Streams | Detención controlada del Worker |
| RNF-04 | OE-06 | Docker / GitHub Actions | Ejecución del pipeline |

### 10.6. Anexo B — Contrato del endpoint de inferencia

```
POST /api/ia/predict
Content-Type: multipart/form-data
Campo: file  (imagen JPEG)

200 OK
{
  "clase": "bostezo",
  "probabilidad": 0.998,
  "tiempo_inferencia_ms": 412
}
```

### 10.7. Anexo C — Estructura del evento en `fatiga_stream`

```json
{
  "tipo_evento": "bostezo",
  "probabilidad": 0.998,
  "timestamp": "2026-12-08T14:32:05Z",
  "vehiculo": "VIN o identificador de la unidad",
  "chofer": "identificador del chofer",
  "viaje": "identificador del viaje"
}
```

*Los valores numéricos de los anexos B y C son ilustrativos. Los nombres exactos de los campos deben verificarse contra el código del repositorio.*

---

*Documento elaborado por el equipo FlotaSegura AI. La redacción se apoyó en Claude (Anthropic) como herramienta de asistencia; el contenido técnico, las decisiones y la validación son responsabilidad del equipo.*
