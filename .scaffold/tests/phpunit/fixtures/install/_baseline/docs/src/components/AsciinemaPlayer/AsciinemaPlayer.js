import React, { useEffect, useRef } from 'react';

const AsciinemaPlayer = ({
  src,
  poster,
  startAt,
  autoPlay = false,
  loop = false,
  preload = true,
  controls = true,
  theme = 'asciinema',
  terminalLineHeight = 1.0,
  terminalFontFamily = 'Consolas, "Courier New", Courier, "Liberation Mono", monospace',
  ...props
}) => {
  const containerRef = useRef(null);

  useEffect(() => {
    const createPlayer = () => {
      if (!containerRef.current || !window.AsciinemaPlayer) {
        return;
      }

      const options = {
        autoPlay,
        loop,
        preload,
        controls,
        theme,
        terminalLineHeight,
        terminalFontFamily,
      };

      if (poster) {
        options.poster = poster;
      }

      if (startAt !== undefined) {
        options.startAt = startAt;
      }

      window.AsciinemaPlayer.create(src, containerRef.current, options);
    };

    const loadAsciinemaPlayer = async () => {
      if (typeof window === 'undefined') {
        return;
      }

      try {
        if (!document.querySelector('link[href*="asciinema-player.css"]')) {
          const link = document.createElement('link');
          link.rel = 'stylesheet';
          link.href =
            'https://cdn.jsdelivr.net/npm/asciinema-player@__VERSION__/dist/bundle/asciinema-player.css';
          document.head.appendChild(link);
        }

        if (window.AsciinemaPlayer) {
          createPlayer();
          return;
        }

        const script = document.createElement('script');
        script.src =
          'https://cdn.jsdelivr.net/npm/asciinema-player@__VERSION__/dist/bundle/asciinema-player.min.js';
        script.onload = createPlayer;
        document.head.appendChild(script);
      } catch (error) {
        console.error('Failed to load Asciinema player:', error);
      }
    };

    loadAsciinemaPlayer();
  }, [
    src,
    poster,
    startAt,
    autoPlay,
    loop,
    preload,
    controls,
    theme,
    terminalLineHeight,
    terminalFontFamily,
  ]);

  return <div ref={containerRef} {...props} />;
};

export default AsciinemaPlayer;
