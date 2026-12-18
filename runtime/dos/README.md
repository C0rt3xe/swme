# DOSBox · js-dos emulators 8.5.3

Движок WDOSBOX поставляется на условиях [GPL версии 2](DOSBox-LICENSE.txt). В архиве SWME файл runtime/dos/dos.gz после распаковки gzip начинается с длины JS в четырёх байтах LE, далее идут wdosbox.js и wdosbox.wasm из пакета emulators 8.5.3. В файле SWME.html те же данные хранятся в dosBundle.

Исходный код и инструкции сборки находятся в [emulators-source.tar.gz](emulators-source.tar.gz) из [репозитория emulators](https://github.com/caiiiycuk/emulators/tree/e6f4e5449a5b17ae3ea0fdccfd453c8d299e9ea5) и [dosbox-source.tar.gz](dosbox-source.tar.gz) из [репозитория DOSBox](https://github.com/js-dos/dosbox/tree/528578d5a6f76afd4d5ef4e722b5670826f1183a). Для полноты дерева поместите исходники второго архива в native/dosbox первого. Интерфейс запуска SWME находится в runtime/dos/host.cjs и studio/dos.gd. Программы DOS и игровые данные в эти архивы не включены.
