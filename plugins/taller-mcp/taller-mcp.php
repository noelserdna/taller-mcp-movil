<?php
/**
 * Plugin Name: Taller MCP
 * Description: Habilidades de ejemplo para el taller «MCP en directo»: listar entradas y crear un borrador con imagen. Se exponen por MCP con el MCP Adapter.
 * Version: 1.0.0
 * Requires at least: 6.9
 * Requires PHP: 8.1
 * License: GPL-2.0-or-later
 */

defined( 'ABSPATH' ) || exit;

/*
 * 1) Categoría: toda habilidad debe pertenecer a una categoría registrada antes.
 */
add_action(
	'wp_abilities_api_categories_init',
	function () {
		wp_register_ability_category(
			'taller-mcp',
			array(
				'label'       => 'Taller MCP',
				'description' => 'Habilidades de demostración del taller MCP.',
			)
		);
	}
);

/*
 * 2) Habilidades. Cada una declara: qué recibe (input_schema), quién puede usarla
 *    (permission_callback) y qué hace (execute_callback). `meta.mcp.public` la publica
 *    solo por MCP; sin eso, la IA no la ve.
 */
add_action(
	'wp_abilities_api_init',
	function () {
		wp_register_ability(
			'taller/listar-entradas',
			array(
				'label'               => 'Listar entradas',
				'description'         => 'Devuelve las últimas entradas del blog (título, estado, fecha, enlace y un extracto).',
				'category'            => 'taller-mcp',
				'input_schema'        => array(
					'type'                 => 'object',
					'properties'           => array(
						'cantidad' => array(
							'type'        => 'integer',
							'description' => 'Cuántas entradas devolver (1-20).',
							'minimum'     => 1,
							'maximum'     => 20,
							'default'     => 5,
						),
						'estado'   => array(
							'type'        => 'string',
							'description' => 'publish (publicadas), draft (borradores) o any (todas).',
							'enum'        => array( 'publish', 'draft', 'any' ),
							'default'     => 'publish',
						),
					),
					'additionalProperties' => false,
				),
				'execute_callback'    => 'taller_mcp_listar_entradas',
				'permission_callback' => function () {
					return current_user_can( 'edit_posts' );
				},
				'meta'                => array(
					'annotations' => array(
						'readonly'    => true,
						'destructive' => false,
						'idempotent'  => true,
					),
					'mcp'         => array( 'public' => true ),
				),
			)
		);

		wp_register_ability(
			'taller/crear-borrador',
			array(
				'label'               => 'Crear borrador',
				'description'         => 'Crea una entrada en BORRADOR (nunca la publica). Opcionalmente descarga una imagen desde una URL, la sube a la biblioteca de medios, la pone como imagen destacada y la inserta al principio del contenido. Devuelve el enlace para editarla.',
				'category'            => 'taller-mcp',
				'input_schema'        => array(
					'type'                 => 'object',
					'properties'           => array(
						'titulo'            => array(
							'type'        => 'string',
							'description' => 'Título de la entrada.',
							'minLength'   => 1,
							'maxLength'   => 200,
						),
						'contenido'         => array(
							'type'        => 'string',
							'description' => 'Texto de la entrada. Separa los párrafos con una línea en blanco.',
							'minLength'   => 1,
						),
						'imagen_url'        => array(
							'type'        => 'string',
							'description' => 'Opcional. URL http(s) de una imagen JPEG/PNG/WebP (por ejemplo, el enlace temporal que da el móvil).',
						),
						'texto_alternativo' => array(
							'type'        => 'string',
							'description' => 'Opcional. Descripción de la imagen para accesibilidad.',
						),
					),
					'required'             => array( 'titulo', 'contenido' ),
					'additionalProperties' => false,
				),
				'execute_callback'    => 'taller_mcp_crear_borrador',
				'permission_callback' => function ( $input = array() ) {
					if ( ! current_user_can( 'edit_posts' ) ) {
						return false;
					}
					// Subir imágenes es un permiso aparte.
					if ( ! empty( $input['imagen_url'] ) && ! current_user_can( 'upload_files' ) ) {
						return false;
					}
					return true;
				},
				'meta'                => array(
					'annotations' => array(
						'readonly'    => false,
						'destructive' => false,
						'idempotent'  => false,
					),
					'mcp'         => array( 'public' => true ),
				),
			)
		);
	}
);

function taller_mcp_listar_entradas( $input = array() ) {
	$cantidad = isset( $input['cantidad'] ) ? (int) $input['cantidad'] : 5;
	$estado   = isset( $input['estado'] ) ? $input['estado'] : 'publish';

	$posts = get_posts(
		array(
			'numberposts' => $cantidad,
			'post_status' => 'any' === $estado ? array( 'publish', 'draft', 'pending', 'future' ) : $estado,
			'orderby'     => 'date',
			'order'       => 'DESC',
		)
	);

	$entradas = array();
	foreach ( $posts as $post ) {
		$entradas[] = array(
			'id'       => $post->ID,
			'titulo'   => get_the_title( $post ),
			'estado'   => $post->post_status,
			'fecha'    => get_the_date( 'c', $post ),
			'enlace'   => 'publish' === $post->post_status ? get_permalink( $post ) : get_preview_post_link( $post ),
			'extracto' => wp_trim_words( wp_strip_all_tags( $post->post_content ), 40 ),
		);
	}

	return array( 'entradas' => $entradas );
}

function taller_mcp_crear_borrador( $input = array() ) {
	$titulo    = sanitize_text_field( $input['titulo'] );
	$contenido = taller_mcp_texto_a_bloques( $input['contenido'] );

	$post_id = wp_insert_post(
		array(
			'post_title'   => $titulo,
			'post_content' => $contenido,
			'post_status'  => 'draft',
			'post_author'  => get_current_user_id(),
		),
		true
	);
	if ( is_wp_error( $post_id ) ) {
		return $post_id;
	}

	$imagen = null;
	if ( ! empty( $input['imagen_url'] ) ) {
		$alt          = isset( $input['texto_alternativo'] ) ? sanitize_text_field( $input['texto_alternativo'] ) : $titulo;
		$adjunto_id   = taller_mcp_descargar_imagen( $input['imagen_url'], $post_id, $alt );
		if ( is_wp_error( $adjunto_id ) ) {
			// El borrador se queda creado; se informa del fallo de la imagen.
			$imagen = array( 'error' => $adjunto_id->get_error_message() );
		} else {
			set_post_thumbnail( $post_id, $adjunto_id );
			$url    = wp_get_attachment_image_url( $adjunto_id, 'large' );
			$bloque = sprintf(
				"<!-- wp:image {\"id\":%d,\"sizeSlug\":\"large\"} -->\n<figure class=\"wp-block-image size-large\"><img src=\"%s\" alt=\"%s\" class=\"wp-image-%d\"/></figure>\n<!-- /wp:image -->\n\n",
				$adjunto_id,
				esc_url( $url ),
				esc_attr( $alt ),
				$adjunto_id
			);
			wp_update_post(
				array(
					'ID'           => $post_id,
					'post_content' => $bloque . $contenido,
				)
			);
			$imagen = array(
				'id'  => $adjunto_id,
				'url' => $url,
			);
		}
	}

	return array(
		'id'            => $post_id,
		'estado'        => 'draft',
		'enlace_editar' => admin_url( 'post.php?post=' . $post_id . '&action=edit' ),
		'enlace_vista'  => get_preview_post_link( $post_id ),
		'imagen'        => $imagen,
	);
}

/**
 * Convierte texto plano en bloques de párrafo de Gutenberg.
 */
function taller_mcp_texto_a_bloques( $texto ) {
	$parrafos = preg_split( '/\R\s*\R/', trim( (string) $texto ) );
	$bloques  = array();
	foreach ( $parrafos as $parrafo ) {
		$parrafo = trim( $parrafo );
		if ( '' === $parrafo ) {
			continue;
		}
		$bloques[] = "<!-- wp:paragraph -->\n<p>" . nl2br( wp_kses_post( $parrafo ) ) . "</p>\n<!-- /wp:paragraph -->";
	}
	return implode( "\n\n", $bloques );
}

/**
 * Descarga una imagen y la añade a la biblioteca de medios.
 *
 * WordPress bloquea por defecto las descargas desde IPs privadas (protección SSRF). Para el
 * taller el móvil está en la red local, así que se permite SOLO el host de esa URL y SOLO
 * durante esta descarga.
 */
function taller_mcp_descargar_imagen( $url, $post_id, $alt ) {
	$url = esc_url_raw( $url );

	// Con el móvil conectado por USB (adb forward) el enlace llega como http://localhost:8080/…,
	// pero dentro de un contenedor «localhost» es el propio contenedor. Si la instalación define
	// TALLER_MCP_HOST_ANFITRION (en Docker: host.docker.internal), se cambia por ese nombre.
	if ( defined( 'TALLER_MCP_HOST_ANFITRION' ) && TALLER_MCP_HOST_ANFITRION ) {
		$url = preg_replace( '#^(https?://)(localhost|127\.0\.0\.1)(?=[:/]|$)#i', '${1}' . TALLER_MCP_HOST_ANFITRION, $url );
	}

	$partes = wp_parse_url( $url );
	if ( empty( $partes['scheme'] ) || ! in_array( $partes['scheme'], array( 'http', 'https' ), true ) || empty( $partes['host'] ) ) {
		return new WP_Error( 'taller_mcp_url', 'La URL de la imagen debe ser http(s).' );
	}

	require_once ABSPATH . 'wp-admin/includes/file.php';
	require_once ABSPATH . 'wp-admin/includes/media.php';
	require_once ABSPATH . 'wp-admin/includes/image.php';

	$host_permitido = strtolower( $partes['host'] );
	$permitir       = function ( $externo, $host ) use ( $host_permitido ) {
		return strtolower( (string) $host ) === $host_permitido ? true : $externo;
	};
	add_filter( 'http_request_host_is_external', $permitir, 10, 2 );
	$tmp = download_url( $url, 60 );
	remove_filter( 'http_request_host_is_external', $permitir, 10 );

	if ( is_wp_error( $tmp ) ) {
		return $tmp;
	}

	$mime         = wp_get_image_mime( $tmp );
	$extensiones  = array(
		'image/jpeg' => 'jpg',
		'image/png'  => 'png',
		'image/webp' => 'webp',
	);
	if ( ! isset( $extensiones[ $mime ] ) ) {
		wp_delete_file( $tmp );
		return new WP_Error( 'taller_mcp_tipo', 'El archivo descargado no es una imagen JPEG, PNG o WebP.' );
	}

	$archivo = array(
		'name'     => 'foto-movil-' . gmdate( 'Ymd-His' ) . '.' . $extensiones[ $mime ],
		'tmp_name' => $tmp,
	);
	$adjunto_id = media_handle_sideload( $archivo, $post_id, $alt );
	if ( is_wp_error( $adjunto_id ) ) {
		wp_delete_file( $tmp );
		return $adjunto_id;
	}
	update_post_meta( $adjunto_id, '_wp_attachment_image_alt', $alt );
	return $adjunto_id;
}
