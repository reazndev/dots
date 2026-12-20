function yank --description 'Copy a file\'s contents to the clipboard'
    if test (count $argv) -ne 1
        echo "Usage: yank <file>" >&2
        return 1
    end
    if not test -f $argv[1]
        echo "yank: $argv[1] is not a file" >&2
        return 1
    end
    wl-copy <$argv[1]
end
