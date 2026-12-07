# Cómo conseguir una cuenta de Google Cloud para el despliegue

Para hacer el despliegue real (SCRUM-34, 35, 37 y 39) se necesita **un proyecto de Google
Cloud con facturación activa**. Con una sola cuenta para todo el equipo basta: quien la cree
invita a los demás.

## Opción A (recomendada): créditos educativos del profesor

Google da créditos a los profesores para sus cursos, y los alumnos los canjean **sin tarjeta
de crédito**.

1. Pedirle al profesor que solicite créditos en
   [Google Cloud para profesores](https://cloud.google.com/edu/faculty)
   ([formulario de créditos para cursos](https://edu.google.com/programs/credits/teaching/)).
2. El profesor recibe un enlace y lo comparte con el grupo.
3. Cada alumno abre el enlace con su correo de la escuela, canjea el cupón y queda una
   *cuenta de facturación* con esos créditos
   ([cómo se canjean](https://docs.cloud.google.com/billing/docs/how-to/edu-grants)).

Mensaje sugerido para el profesor:

> Profe, para la Unidad 6 (Despliegue) necesitamos desplegar el proyecto de flotillas en
> Google Cloud Run. ¿Podría solicitar créditos educativos de Google Cloud para el grupo
> (cloud.google.com/edu/faculty), o nos indica si la escuela tiene un sandbox que podamos usar?
> Ya tenemos los scripts listos; solo nos falta la cuenta.

## Opción B: prueba gratuita personal (300 USD)

Las cuentas nuevas de Google Cloud reciben
[300 USD de crédito por 90 días](https://cloud.google.com/free).

1. Entra a <https://console.cloud.google.com> con una cuenta de Gmail que **nunca** haya
   usado Google Cloud.
2. Clic en **Prueba gratuita / Activar**. Pide una **tarjeta de débito o crédito** solo para
   verificar identidad; no cobra nada mientras no actives una cuenta de pago
   ([preguntas frecuentes](https://cloud.google.com/signup-faqs)).
3. Al terminar los 90 días o los 300 USD, los recursos se detienen. No hay cobro sorpresa.

Con este proyecto (unos 25 USD al mes con Cloud SQL y el worker encendidos) el crédito
alcanza de sobra para el semestre.

## Una vez que tengas cuenta

1. En la consola: **Seleccionar proyecto → Proyecto nuevo**, por ejemplo `flotillas-ia-2026`.
   Anota el **ID del proyecto** (puede ser distinto al nombre).
2. Revisa en **Facturación** que el proyecto esté ligado a la cuenta con créditos.
3. Invita al equipo: **IAM y administración → IAM → Otorgar acceso**, con su correo y el
   rol **Propietario** (para un proyecto escolar está bien).
4. Abre **Cloud Shell** (el ícono `>_` arriba a la derecha). Ya trae `gcloud`, `git` y
   `docker`, así que no hay que instalar nada en tu computadora.
5. En Cloud Shell:
   ```bash
   git clone https://github.com/AngelCanelaaa/gestion-flotillas-ia.git
   cd gestion-flotillas-ia
   git checkout develop
   PROJECT_ID=flotillas-ia-2026 bash deploy/01-setup-gcp.sh
   PROJECT_ID=flotillas-ia-2026 bash deploy/02-deploy.sh
   ```
   Antes necesitas el *connection string* de MongoDB Atlas y la URL de Redis (ver
   [infraestructura.md](infraestructura.md), sección 3).

## Lo que hay que conseguir además de la cuenta

| Qué | Dónde | Costo |
|---|---|---|
| MongoDB | [MongoDB Atlas](https://www.mongodb.com/cloud/atlas/register), cluster M0 | Gratis |
| Redis | [Redis Cloud](https://redis.io/try-free/) o [Upstash](https://upstash.com) | Gratis |
| Modelo `modelo_fatiga.keras` | Pedírselo a Angel o Katia (no está en git) | — |
