$code = 'import sys; print(repr(sys.argv))'
& python -c $code 'pa"ss wor$d x'
& python -c $code 'simple'
& python -c $code 'has$dollar'
& python -c $code "has'squote"
